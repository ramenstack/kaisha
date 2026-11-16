import Foundation

/// Result of a finished child process.
public struct ProcessResult: Sendable, Equatable {
    public let exitCode: Int32
    public let stdout: Data
    public let stderr: Data
    public let timedOut: Bool
}

public enum ProcessRunnerError: Error, Sendable, Equatable {
    case launchFailed(String)
}

/// Spawns processes with argv arrays — never through a shell (PRD §13.1 Flow D).
public protocol ProcessRunning: Sendable {
    func run(
        executable: URL,
        arguments: [String],
        environment: [String: String]?,
        currentDirectory: URL?,
        timeout: Duration
    ) async throws -> ProcessResult
}

public struct ProcessRunner: ProcessRunning {
    /// Output beyond this is discarded to bound memory.
    public let maxOutputBytes: Int

    public init(maxOutputBytes: Int = 4 * 1024 * 1024) {
        self.maxOutputBytes = maxOutputBytes
    }

    public func run(
        executable: URL,
        arguments: [String],
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil,
        timeout: Duration = .seconds(5)
    ) async throws -> ProcessResult {
        let limit = maxOutputBytes
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                if let environment { process.environment = environment }
                if let currentDirectory { process.currentDirectoryURL = currentDirectory }
                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: ProcessRunnerError.launchFailed(String(describing: error)))
                    return
                }

                let box = ProcessBox(process)
                let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
                timer.schedule(deadline: .now() + timeout.timeInterval)
                timer.setEventHandler { box.terminateForTimeout() }
                timer.resume()

                let stderrData = LockedData()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stderrData.set(stderrPipe.fileHandleForReading.readDataToEndOfFile().prefix(64 * 1024))
                    group.leave()
                }
                let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile().prefix(limit)
                group.wait()
                process.waitUntilExit()
                timer.cancel()

                continuation.resume(
                    returning: ProcessResult(
                        exitCode: process.terminationStatus,
                        stdout: Data(stdoutData),
                        stderr: stderrData.get(),
                        timedOut: box.didTimeOut
                    ))
            }
        }
    }
}

extension Duration {
    /// The duration in seconds as a `TimeInterval`.
    public var timeInterval: TimeInterval {
        let parts = components
        return TimeInterval(parts.seconds) + TimeInterval(parts.attoseconds) / 1e18
    }
}

/// `Process` is not `Sendable`, but `terminate()` is safe to call from any thread;
/// all other access stays on the spawning queue. The flag is lock-protected.
private final class ProcessBox: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var timedOut = false

    init(_ process: Process) { self.process = process }

    func terminateForTimeout() {
        lock.withLock { timedOut = true }
        if process.isRunning { process.terminate() }
    }

    var didTimeOut: Bool { lock.withLock { timedOut } }
}

private final class LockedData: @unchecked Sendable {  // guarded by `lock`
    private let lock = NSLock()
    private var data = Data()

    func set(_ value: Data) { lock.withLock { data = value } }
    func get() -> Data { lock.withLock { data } }
}
