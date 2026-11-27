import Foundation

/// A scripted office (FR-30): sessions and timed activity changes, replayed instead of live
/// sources so every state and animation can be previewed. Files live in `Simulator/*.json`.
public struct SimulatorTimeline: Sendable, Equatable {
    public struct Session: Sendable, Equatable {
        public var key: String
        public var name: String
        public var project: String
        public var branch: String?
        public var entrypoint: Entrypoint
        /// Hours this session has been quiet when the timeline starts (shows the waiting room, FR-32).
        public var quietHours: Double?
    }

    public struct Step: Sendable, Equatable {
        public var at: TimeInterval
        public var session: String
        public var activity: Activity
    }

    public var name: String
    public var loops: Bool
    public var duration: TimeInterval
    public var sessions: [Session]
    public var steps: [Step]
    public var limits: (fiveHour: Double?, sevenDay: Double?)
    public var todayCostUSD: Decimal
    public var todayTokens: Int64

    public static func == (lhs: SimulatorTimeline, rhs: SimulatorTimeline) -> Bool {
        lhs.name == rhs.name && lhs.steps == rhs.steps && lhs.sessions == rhs.sessions && lhs.duration == rhs.duration
    }

    /// How long a `leaving` session stays before it's gone.
    static let leaveDuration: TimeInterval = 3

    // MARK: Parsing

    public enum ParseError: Error, Equatable {
        case invalid(String)
    }

    public static func parse(_ data: Data) throws -> SimulatorTimeline {
        guard let root = try? JSONValue(data: data), root.object != nil else {
            throw ParseError.invalid("not a JSON object")
        }
        let sessions = try (root["sessions"]?.array ?? []).map { item -> Session in
            guard let key = item["key"]?.nonEmptyString, let name = item["name"]?.nonEmptyString else {
                throw ParseError.invalid("session needs key and name")
            }
            return Session(
                key: key, name: Validate.clamp(name, maxLength: 60), project: item["project"]?.nonEmptyString ?? name,
                branch: item["branch"]?.nonEmptyString,
                entrypoint: item["entrypoint"]?.string == "claude-desktop" ? .claudeDesktop : .cli,
                quietHours: item["quietHours"]?.double.flatMap { (0...1_000).contains($0) ? $0 : nil })
        }
        let keys = Set(sessions.map(\.key))
        let steps = try (root["steps"]?.array ?? []).map { item -> Step in
            guard let at = item["at"]?.double, at >= 0, let key = item["session"]?.string, keys.contains(key),
                let code = item["activity"]?.string, let activity = activity(code, item)
            else {
                throw ParseError.invalid("bad step: \(item["session"]?.string ?? "?") @ \(item["at"]?.double ?? -1)")
            }
            return Step(at: at, session: key, activity: activity)
        }
        .sorted { $0.at < $1.at }
        let last = steps.last?.at ?? 0
        return SimulatorTimeline(
            name: root["name"]?.nonEmptyString ?? "timeline", loops: root["loop"]?.bool ?? true,
            duration: max(root["duration"]?.double ?? last + 10, last + 1), sessions: sessions, steps: steps,
            limits: (root["limits"]?["fiveHour"]?.double, root["limits"]?["sevenDay"]?.double),
            todayCostUSD: root["today"]?["costUSD"]?.double.flatMap { Decimal(string: String(format: "%.2f", $0)) }
                ?? 0,
            todayTokens: Int64(root["today"]?["tokens"]?.double ?? 0))
    }

    /// Activity codes as in `Activity.code`, with optional parameters on the step.
    static func activity(_ code: String, _ step: JSONValue) -> Activity? {
        let target = step["target"]?.string
        switch code {
        case "arriving": return .arriving
        case "leaving": return .leaving
        case "thinking": return .thinking
        case "coding": return .coding(target: target)
        case "running": return .running(target: target)
        case "reading": return .reading(target: target)
        case "delegating": return .delegating(count: step["count"]?.int ?? 2)
        case "needsPermission": return .needsPermission(tool: step["tool"]?.string)
        case "needsAnswer": return .needsAnswer
        case "waitingOnPR":
            let pr = step["pr"]
            return .waitingOnPR(
                PRStatus(
                    number: pr?["number"]?.int ?? 1, url: nil, title: pr?["title"]?.string ?? "Simulated PR",
                    ci: pr?["ci"]?.string.flatMap(PRStatus.CI.init(rawValue:)) ?? .pending,
                    review: pr?["review"]?.string.flatMap(PRStatus.Review.init(rawValue:)) ?? .required,
                    checkedAt: .distantPast))
        case "idle": return .idle
        case "napping": return .napping
        case "done": return .done
        case "error": return .error(step["error"]?.string)
        case "compacting": return .compacting
        case "rateLimited": return .rateLimited(resetsAt: nil)
        case "unknown": return .unknown
        default: return nil
        }
    }

    // MARK: Playback

    /// The office `elapsed` seconds into the timeline (looping if the timeline loops).
    public func snapshot(at elapsed: TimeInterval, now: Date) -> OfficeSnapshot {
        let time = loops ? elapsed.truncatingRemainder(dividingBy: duration) : min(elapsed, duration)
        var seated: [SessionState] = []
        var overflow: [SessionState] = []
        var waiting: [SessionState] = []
        for (index, session) in sessions.enumerated() {
            guard let step = steps.last(where: { $0.session == session.key && $0.at <= time }) else { continue }
            if step.activity == .leaving, time - step.at > Self.leaveDuration { continue }
            var state = SessionState(
                id: Self.sessionId(index), rootId: ClaudeRoot.defaultId, name: session.name,
                cwd: "/Simulator/\(session.project)", entrypoint: session.entrypoint, activity: step.activity,
                now: now.addingTimeInterval(-(time - step.at)))
            state.gitBranch = session.branch
            if case .waitingOnPR(let pr) = step.activity { state.pr = pr }
            if let hours = session.quietHours {
                state.idleStartedAt = now.addingTimeInterval(-(hours * 3600 + time))
            }
            let threshold = WaitingRoom.threshold(hours: WaitingRoom.defaultHours)
            if WaitingRoom.isWaiting(state, now: now, after: threshold) {
                waiting.append(state)
            } else if index < 12 {
                state.deskIndex = index
                seated.append(state)
            } else {
                overflow.append(state)
            }
        }
        let limits =
            limits.fiveHour == nil && limits.sevenDay == nil
            ? nil
            : PlanLimits(
                rootId: ClaudeRoot.defaultId, capturedAt: now,
                fiveHour: limits.fiveHour.map { .init(usedPercentage: $0, resetsAt: now.addingTimeInterval(2 * 3600)) },
                sevenDay: limits.sevenDay.map { .init(usedPercentage: $0, resetsAt: now.addingTimeInterval(3 * 86400)) }
            )
        let usage = UsageSummary(
            today: UsageTotals(tokens: TokenCounts(input: todayTokens), costUSD: todayCostUSD),
            last7Days: UsageTotals(tokens: TokenCounts(input: todayTokens * 5), costUSD: todayCostUSD * 5),
            isComplete: true)
        return OfficeSnapshot(
            seated: seated, overflow: overflow, waitingRoom: WaitingRoom.ordered(waiting),
            needsYouCount: (seated + overflow).count { $0.activity.needsYou },
            health: SourceHealth(), usage: usage, limits: limits, generatedAt: now)
    }

    /// Stable, valid session ids for simulated sessions.
    static func sessionId(_ index: Int) -> String { String(format: "5150a000-0000-4000-8000-%012d", index + 1) }
}
