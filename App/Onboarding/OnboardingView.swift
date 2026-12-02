import KaishaCore
import SwiftUI

/// First-run onboarding (Phase 1.1): what Kaisha reads, the Enhanced Mode offer, and the
/// permissions macOS may ask for — explained up front, requested only when needed.
struct OnboardingView: View {
    enum Page: Int, CaseIterable {
        case reads, enhanced, permissions

        var title: String {
            switch self {
            case .reads: "Welcome to Kaisha"
            case .enhanced: "Enhanced Mode (optional)"
            case .permissions: "Permissions, only when needed"
            }
        }
    }

    let store: Store
    var onReviewEnhancedMode: () -> Void
    var onFinish: () -> Void

    @State private var page: Page
    @AppStorage(AlertCenter.Keys.sound) private var sound = false
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    init(
        store: Store, onReviewEnhancedMode: @escaping () -> Void, onFinish: @escaping () -> Void, page: Page = .reads
    ) {
        self.store = store
        self.onReviewEnhancedMode = onReviewEnhancedMode
        self.onFinish = onFinish
        _page = State(initialValue: page)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
            }
            Divider()
            footer
        }
        .frame(width: 560, height: 620)
        .background(Theme.surface)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text("会")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Theme.accentFill, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Step \(page.rawValue + 1) of \(Page.allCases.count)")
                    .font(.callout).foregroundStyle(Theme.textMuted)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .reads: reads
        case .enhanced: enhanced
        case .permissions: permissions
        }
    }

    private var reads: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "Kaisha shows every Claude Code session on this Mac as a salaryman in a small office: "
                    + "who is working, who needs you, and how much of your plan is left."
            )
            .font(.body)
            Text("What Kaisha reads").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(Onboarding.sources(paths: store.paths)) { source in
                row(
                    symbol: "doc.text.magnifyingglass", title: source.title, detail: source.detail,
                    code: source.location)
            }
            Text("What it never does").font(.headline).accessibilityAddTraits(.isHeader)
            bullet(
                "network.slash",
                "Sends nothing anywhere, unless you turn on limit checks for the Time card. No accounts, no analytics.")
            bullet("eye.slash", "Never stores your prompts, code, commands or tool output.")
            bullet(
                "lock.shield",
                "Never changes Claude Code's settings unless you turn on Enhanced Mode, and then only after you review the exact change."
            )
        }
    }

    private var enhanced: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "Kaisha works without any setup. Enhanced Mode adds a few background hooks so the office "
                    + "reacts the moment something happens."
            )
            Text("What it adds").font(.headline).accessibilityAddTraits(.isHeader)
            bullet(
                "bolt.horizontal",
                "Live poses per tool: editing, running, reading, within a quarter second.")
            bullet("seal", "\"Needs you\" the moment a permission prompt appears.")
            bullet(
                "clock", "Your 5-hour and weekly plan limits on the time card, and exact session cost.")
            Text("What it changes").font(.headline).accessibilityAddTraits(.isHeader)
            bullet(
                "doc.badge.gearshape",
                "Adds hooks to \(settingsPath) and wraps your status line. Your own status line keeps working."
            )
            bullet(
                "arrow.uturn.backward",
                "A backup is taken first, and you can remove it any time in Settings.")
            HStack(spacing: 12) {
                if store.enhancedModeInstalled {
                    Label("Enhanced Mode is on", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.doneText)
                } else {
                    Button("Review Enhanced Mode…", action: onReviewEnhancedMode)
                    Text(
                        "Opens Settings with the exact change. Nothing is installed until you click Enable there."
                    )
                    .font(.caption).foregroundStyle(Theme.textMuted)
                }
            }
            .padding(.top, 4)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "Kaisha doesn't ask for anything now. macOS may ask later, at the moment a feature needs it:"
            )
            ForEach(Onboarding.permissions) { permission in
                row(symbol: permission.symbol, title: permission.title, detail: permission.when, code: nil)
            }
            Text("A few preferences").font(.headline).accessibilityAddTraits(.isHeader)
            Toggle("Open Kaisha when you log in", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in launchAtLogin = LaunchAtLogin.set(enabled) }
            Toggle(
                "Office sounds: a chime when a session needs you, a hanko thump when a request is answered",
                isOn: $sound)
            Text("Everything here, and notifications, can be changed later in Settings → General.")
                .font(.caption).foregroundStyle(Theme.textMuted)
        }
    }

    private var settingsPath: String {
        let url = store.paths.claudeRoots.first?.path.appending(path: "settings.json")
        return store.paths.abbreviate(url?.path ?? "~/.claude/settings.json")
    }

    private var footer: some View {
        HStack {
            Button("Skip") { onFinish() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            HStack(spacing: 6) {
                ForEach(Page.allCases, id: \.self) { item in
                    Circle()
                        .fill(item == page ? Theme.accent : Theme.border)
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(page.rawValue + 1) of \(Page.allCases.count)")
            Spacer()
            if let previous = Page(rawValue: page.rawValue - 1) {
                Button("Back") { page = previous }
            }
            if let next = Page(rawValue: page.rawValue + 1) {
                Button("Next") { page = next }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Open the Office") { onFinish() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private func row(symbol: String, title: String, detail: String, code: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.textMuted).frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.medium))
                if let code {
                    Text(code).font(.caption.monospaced()).foregroundStyle(Theme.textMuted).textSelection(
                        .enabled)
                }
                Text(detail).font(.callout).foregroundStyle(Theme.textMuted).fixedSize(
                    horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Theme.textMuted)
        }
    }
}
