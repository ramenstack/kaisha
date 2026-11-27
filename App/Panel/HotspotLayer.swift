import KaishaCore
import SwiftUI

/// Invisible, accessible hit targets over each salaryman (FR-19, FR-22 – FR-24): hover shows the
/// card, click focuses the session, right-click opens the menu, VoiceOver reads each desk.
struct HotspotLayer: View {
    let sessions: [SessionState]
    let points: [String: CGPoint]
    let scale: CGFloat
    let interaction: OfficeInteraction
    let paths: Paths
    var onSelect: () -> Void = {}

    var body: some View {
        let canvas = OfficeLayout.canvas
        ZStack(alignment: .topLeading) {
            ForEach(sessions) { session in
                if let point = points[session.id] {
                    hotspot(session)
                        .frame(width: 30 * scale, height: 50 * scale)
                        .position(x: point.x * scale, y: (canvas.height - point.y - 20) * scale)
                }
            }
            if let id = interaction.cardId, let session = sessions.first(where: { $0.id == id }),
                let point = points[id]
            {
                SessionCardView(session: session, displayName: interaction.displayName(session), paths: paths)
                    .position(cardPosition(for: point))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(width: canvas.width * scale, height: canvas.height * scale)
    }

    private func hotspot(_ session: SessionState) -> some View {
        let selected = interaction.selectedId == session.id
        return RoundedRectangle(cornerRadius: 4 * scale)
            .strokeBorder(selected ? Theme.accent : .clear, lineWidth: 2)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    interaction.cardId = session.id
                } else if interaction.cardId == session.id {
                    interaction.cardId = nil
                }
            }
            .onTapGesture {
                interaction.selectedId = session.id
                interaction.focus(session)
                onSelect()
            }
            .contextMenu { menu(for: session) }
            .accessibilityElement()
            .accessibilityLabel(accessibilityLabel(session))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { interaction.focus(session) }
            .accessibilityAction(named: "Show details") { interaction.cardId = session.id }
            .accessibilityAction(named: "Copy session ID") { interaction.copySessionId(session) }
            .accessibilityActions {
                if interaction.canClose(session) {
                    Button("Close session") { interaction.close(session) }
                }
            }
    }

    @ViewBuilder private func menu(for session: SessionState) -> some View {
        Button("Focus") { interaction.focus(session) }
        Button("Open PR") { interaction.openPR(session) }.disabled(session.pr?.url == nil)
        Button("Reveal Project in Finder") { interaction.revealProject(session) }
        Button("Copy Session ID") { interaction.copySessionId(session) }
        Divider()
        Button("Rename Label…") { interaction.rename(session) }
        Button(interaction.isPinned(session) ? "Unpin Desk" : "Pin Desk") { interaction.togglePin(session) }
            .disabled(session.deskIndex == nil)
        if interaction.canClose(session) {
            Divider()
            Button("Close Session…", role: .destructive) { interaction.close(session) }
        }
    }

    /// "<name>, <activity>, <elapsed>" (FR-19) — never paths or targets.
    private func accessibilityLabel(_ session: SessionState) -> String {
        let elapsed = Duration.seconds(max(0, Date().timeIntervalSince(session.activitySince)))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 1))
        return "\(interaction.displayName(session)), \(session.activity.genericLabel), \(elapsed)"
    }

    /// Above-right of the character, kept inside the office.
    private func cardPosition(for point: CGPoint) -> CGPoint {
        let canvas = OfficeLayout.canvas
        let width: CGFloat = 280
        let height: CGFloat = 170
        let anchorX = point.x * scale
        let anchorY = (canvas.height - point.y - 50) * scale
        let x = min(max(width / 2 + 4, anchorX + width / 2 - 20), canvas.width * scale - width / 2 - 4)
        let y = min(max(height / 2 + 4, anchorY - height / 2), canvas.height * scale - height / 2 - 4)
        return CGPoint(x: x, y: y)
    }
}
