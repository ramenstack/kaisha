import KaishaCore
import SwiftUI

/// Diagnostics (FR-29): source health, recent events (metadata only), time to notice, and a
/// redacted report to copy into a support message.
struct DiagnosticsView: View {
    let store: Store
    @State private var diagnostics: DiagnosticsSnapshot?
    @State private var copied = false

    var body: some View {
        Group {
            if let diagnostics {
                content(diagnostics)
            } else {
                ContentUnavailableView(
                    "Starting up", systemImage: "stethoscope",
                    description: Text(
                        store.simulating == nil ? "Waiting for the first data." : "Not available while simulating."))
            }
        }
        .frame(minWidth: 560, minHeight: 520)
        .background(Theme.surface)
        .task {
            while !Task.isCancelled {
                diagnostics = await store.diagnostics()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func content(_ diagnostics: DiagnosticsSnapshot) -> some View {
        let health = diagnostics.health
        return VStack(alignment: .leading, spacing: 0) {
            Form {
                sources(health)
                Section("Time to notice (hook → office)") {
                    NoticeHistogram(buckets: diagnostics.log.noticeBuckets)
                }
                Section("Recent events (metadata only)") {
                    if diagnostics.log.events.isEmpty {
                        Text("No events yet").foregroundStyle(Theme.textMuted)
                    }
                    ForEach(diagnostics.log.events.reversed().prefix(200)) { event in
                        HStack(spacing: 8) {
                            Text(event.at, format: .dateTime.hour().minute().second())
                                .font(.caption.monospacedDigit()).foregroundStyle(Theme.textMuted)
                            Text(event.source.rawValue).font(.caption.weight(.medium)).frame(
                                width: 74, alignment: .leading)
                            Text(event.kind + (event.tool.map { " · \($0)" } ?? "")).font(.caption).lineLimit(1)
                            Spacer()
                            if let session = event.session {
                                Text("#\(session)").font(.caption2.monospaced()).foregroundStyle(Theme.textMuted)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Text("The report has no session names, paths or content.").font(.caption).foregroundStyle(
                    Theme.textMuted)
                Spacer()
                Button(copied ? "Copied" : "Copy diagnostics") { copy(diagnostics) }
            }
            .padding(12)
        }
    }

    private func source(_ title: String, ok: Bool, detail: String, neutral: Bool = false) -> some View {
        let (symbol, color): (String, Color) =
            ok
            ? ("checkmark.circle.fill", Theme.done)
            : neutral ? ("minus.circle", Theme.textMuted) : ("exclamationmark.triangle.fill", Theme.warning)
        return LabeledContent {
            Text(detail).font(.caption).foregroundStyle(Theme.textMuted)
        } label: {
            Label(title, systemImage: symbol).foregroundStyle(color == Theme.textMuted ? Theme.textPrimary : color)
        }
        .accessibilityElement(children: .combine)
    }

    /// Each data source and its last activity.
    private func sources(_ health: SourceHealth) -> some View {
        Section("Sources") {
            source(
                "Session registry", ok: health.registryLastScan != nil && health.missingRoots.isEmpty,
                detail: "last scan \(ago(health.registryLastScan))"
                    + (health.missingRoots.isEmpty ? "" : " · \(health.missingRoots.count) root(s) missing"))
            source(
                "Agents CLI", ok: health.claudeCLIPath != nil && health.agentsLastError == nil,
                detail: health.claudeCLIPath == nil
                    ? "claude not found" : "last OK \(ago(health.agentsLastSuccess))")
            source(
                "Transcripts", ok: health.transcriptsLastRead != nil,
                detail: "last read \(ago(health.transcriptsLastRead))"
                    + (health.transcriptBacklogBytes > 0
                        ? " · catching up \(health.transcriptBacklogBytes / 1_000_000) MB" : ""))
            source(
                "Hooks (Enhanced)", ok: health.ingestListening && health.hooksLastEvent != nil,
                detail: health.ingestListening
                    ? "listening · last event \(ago(health.hooksLastEvent))" : "not listening",
                neutral: health.hooksLastEvent == nil)
            source(
                "Status line (Enhanced)", ok: health.statusLineLastEvent != nil,
                detail: "last \(ago(health.statusLineLastEvent))", neutral: health.statusLineLastEvent == nil)
            source(
                "Plan-limit checks", ok: health.limitsCheck.enabled && health.limitsCheck.lastError == nil,
                detail: limitsCheck(health.limitsCheck), neutral: !health.limitsCheck.enabled)
            source(
                "GitHub CLI", ok: health.github == .ok, detail: github(health.github),
                neutral: health.github == .notChecked)
        }
    }

    /// ADR-0007: off, running, the last failure, or when the last one ran.
    private func limitsCheck(_ status: LimitsCheckStatus) -> String {
        guard status.enabled else { return "off" }
        if status.running { return "checking…" }
        if let error = status.lastError { return "failed: \(error)" }
        return status.lastAttempt == nil ? "on · none yet" : "last \(ago(status.lastAttempt))"
    }

    private func github(_ health: PRWatcher.Health) -> String {
        switch health {
        case .notChecked: "not needed yet"
        case .ok: "working"
        case .ghMissing: "gh not installed — PR status off (brew install gh)"
        case .unauthenticated: "gh not signed in — run gh auth login"
        case .failing(let reason): reason
        }
    }

    private func ago(_ date: Date?) -> String {
        guard let date else { return "never" }
        return date.formatted(.relative(presentation: .numeric))
    }

    private func copy(_ diagnostics: DiagnosticsSnapshot) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnostics.report(appVersion: version, osVersion: os), forType: .string)
        copied = true
    }
}

/// Bars for each time-to-notice bucket.
private struct NoticeHistogram: View {
    let buckets: [Int]

    var body: some View {
        let peak = max(1, buckets.max() ?? 1)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(Array(zip(DiagnosticsLog.bucketLabels, buckets).enumerated()), id: \.offset) { index, pair in
                VStack(spacing: 4) {
                    Text("\(pair.1)").font(.caption2.monospacedDigit())
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index < 4 ? Theme.done : Theme.warning)
                        .frame(width: 28, height: max(2, 60 * CGFloat(pair.1) / CGFloat(peak)))
                    Text(pair.0).font(.caption2).foregroundStyle(Theme.textMuted)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
