import KaishaCore
import Observation
import SwiftUI

/// The single source of UI state: the latest `OfficeSnapshot` from the Core pipeline.
@MainActor
@Observable
final class Store {
    private(set) var snapshot: OfficeSnapshot = .empty
    let paths: Paths

    @ObservationIgnored private var pipeline: SessionPipeline?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let widgetWriter = WidgetSnapshotWriter()

    init(paths: Paths = .resolve()) {
        self.paths = paths
    }

    func start() {
        guard task == nil else { return }
        let pipeline = SessionPipeline(paths: paths)
        self.pipeline = pipeline
        task = Task { [weak self] in
            let stream = await pipeline.snapshots()
            for await snapshot in stream {
                self?.apply(snapshot)
            }
        }
    }

    private func apply(_ snapshot: OfficeSnapshot) {
        self.snapshot = snapshot
        widgetWriter.write(snapshot)
        #if DEBUG
            writeDebugState(snapshot)
        #endif
    }

    #if DEBUG
        /// Debug builds only: dumps labels and states (never paths or targets) to
        /// `<appSupport>/debug-state.json` so the office can be verified from a shell.
        private func writeDebugState(_ snapshot: OfficeSnapshot) {
            let sessions = snapshot.allSessions.map { session in
                [
                    "name": session.name,
                    "activity": session.activity.code,
                    "desk": session.deskIndex.map(String.init) ?? "overflow",
                    "entrypoint": session.entrypoint.displayName,
                ]
            }
            let state: [String: Any] = [
                "generatedAt": ISO8601DateFormatter().string(from: snapshot.generatedAt),
                "needsYou": snapshot.needsYouCount,
                "sessions": sessions,
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
            else { return }
            try? SecureFile.write(data, to: paths.appSupport.appending(path: "debug-state.json"))
        }
    #endif
}
