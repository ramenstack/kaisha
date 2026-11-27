import KaishaCore
import SwiftUI

/// Settings → Enhanced Mode (FR-6): what it does, the exact settings.json change, Enable/Disable.
struct EnhancedModeView: View {
    @State var model: EnhancedModeModel
    let health: SourceHealth
    let paths: Paths

    var body: some View {
        Form {
            Section {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enhanced Mode").font(.headline)
                        Text("Know within a second when a session needs you, and see plan limits and live cost.")
                            .font(.callout).foregroundStyle(Theme.textMuted)
                    }
                    Spacer()
                    statusPill
                }
            }

            Section("What it changes") {
                bullet("bolt.horizontal", "Adds background hooks to \(paths.abbreviate(model.settingsPath)).")
                bullet("lock.shield", "Hooks run asynchronously: they can't block, approve or change a session.")
                bullet(
                    "text.alignleft", "Wraps your status line — your own status line still renders exactly as before.")
                bullet("arrow.uturn.backward", "A backup is taken first; Disable restores your original settings.")
            }

            if model.phase != .on, let preview = model.preview {
                Section("Exact change") {
                    DiffPreview(diff: preview.diff)
                }
            }

            Section {
                actions
                if case .problem(let reason) = model.phase {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(Theme.warningText)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if let message = model.message {
                    Text(message).font(.callout).foregroundStyle(Theme.textMuted).textSelection(.enabled)
                }
                if model.phase == .on {
                    LabeledContent("Last hook event", value: relative(health.hooksLastEvent))
                    LabeledContent("Last status line", value: relative(health.statusLineLastEvent))
                    if let backup = model.lastBackup {
                        LabeledContent("Backup") {
                            Button(paths.abbreviate(backup)) {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: backup)])
                            }
                            .buttonStyle(.link)
                        }
                    }
                    Text("Sessions started before you enabled it need a restart to send events.")
                        .font(.caption).foregroundStyle(Theme.textMuted)
                }
                if !health.ingestListening, let error = health.ingestError {
                    Label("Kaisha can't listen for events: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warningText).font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refresh() }
    }

    @ViewBuilder private var actions: some View {
        HStack {
            switch model.phase {
            case .on:
                Button("Disable Enhanced Mode", role: .destructive) { model.disable() }
            case .partial:
                // No Return default: changing settings.json takes a deliberate click (PRD §13.4), even
                // when a kaisha:// link opened this pane in front of whatever you were typing in.
                Button("Repair") { model.enable() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                Button("Disable", role: .destructive) { model.disable() }
            case .off:
                Button("Enable Enhanced Mode") { model.enable() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(model.preview == nil)
            case .problem:
                Button("Try again") { model.refresh() }
            }
            if model.busy { ProgressView().controlSize(.small) }
        }
        .disabled(model.busy)
    }

    private var statusPill: some View {
        let pill: (label: String, symbol: String) =
            switch model.phase {
            case .on: ("On", "checkmark.circle.fill")
            case .off: ("Off", "circle")
            case .partial: ("Partly on", "exclamationmark.circle.fill")
            case .problem: ("Problem", "exclamationmark.triangle.fill")
            }
        let color: Color =
            switch model.phase {
            case .on: Theme.doneText
            case .off: Theme.textMuted
            case .partial: Theme.warningText
            case .problem: Theme.accentText
            }
        return Label(pill.label, systemImage: pill.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.12)))
            .accessibilityLabel("Enhanced Mode \(pill.label)")
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(.callout)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.textMuted)
        }
    }

    private func relative(_ date: Date?) -> String {
        guard let date else { return "None yet" }
        return date.formatted(.relative(presentation: .named))
    }
}

/// The settings.json diff: added lines green, removed red, unchanged context collapsed.
struct DiffPreview: View {
    let diff: [DiffLine]

    var body: some View {
        let added = diff.filter { $0.kind == .added }.count
        let removed = diff.filter { $0.kind == .removed }.count
        VStack(alignment: .leading, spacing: 6) {
            Text("\(added) lines added, \(removed) removed")
                .font(.caption).foregroundStyle(Theme.textMuted)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visibleLines.enumerated()), id: \.offset) { _, line in
                        row(line)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 140, maxHeight: 260)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Settings change: \(added) lines added, \(removed) removed")
    }

    /// Changed lines with two lines of context; long unchanged runs become "⋯".
    private var visibleLines: [DiffLine?] {
        let near = Set(
            diff.indices.filter { diff[$0].kind != .same }.flatMap { max(0, $0 - 2)...min(diff.count - 1, $0 + 2) })
        var lines: [DiffLine?] = []
        for index in diff.indices {
            if near.contains(index) {
                lines.append(diff[index])
            } else if lines.last.map({ $0 != nil }) ?? true {
                lines.append(nil)
            }
        }
        return lines
    }

    private func row(_ line: DiffLine?) -> some View {
        let (prefix, color): (String, Color) =
            switch line?.kind {
            case .added: ("+", Theme.doneText)
            case .removed: ("−", Theme.accentText)
            case .same: (" ", Theme.textMuted)
            case nil: ("⋯", Theme.textMuted)
            }
        return Text("\(prefix) \(line?.text ?? "")")
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(line?.kind == .same ? Theme.textMuted : Theme.textPrimary)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(line.map { $0.kind == .same ? Color.clear : color.opacity(0.12) } ?? Color.clear)
            .textSelection(.enabled)
    }
}
