import KaishaCore
import SpriteKit
import SwiftUI

/// The Waiting Room window (FR-32): the 2F lounge where quiet sessions wait, the rules for who
/// moves here and when they leave, and a clickable list.
struct WaitingRoomView: View {
    let store: Store
    let panel: OfficePanelController

    @AppStorage(Store.Keys.waitingRoomHours) private var waitHours = WaitingRoom.defaultHours
    @AppStorage(Store.Keys.waitingRoomRemoveHours) private var removeHours = WaitingRoom.defaultRemoveHours
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = WaitingRoomScene()

    var body: some View {
        let waiting = store.snapshot.waitingRoom
        VStack(alignment: .leading, spacing: 12) {
            header(waiting.count)
            SpriteView(scene: scene)
                .aspectRatio(OfficeLayout.canvas.width / OfficeLayout.canvas.height, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(
                    waiting.isEmpty
                        ? "Waiting room floor, empty" : "Waiting room floor, \(waiting.count) sessions dozing")
            rules
            Divider()
            list(waiting)
        }
        .padding(16)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 640)
        .onAppear { refresh(waiting) }
        .onChange(of: waiting) { _, now in refresh(now) }
        .onChange(of: waitHours) {
            store.applyOfficeSettings()
            refresh(store.snapshot.waitingRoom)
        }
        .onChange(of: removeHours) {
            store.applyOfficeSettings()
            refresh(store.snapshot.waitingRoom)
        }
    }

    private func refresh(_ waiting: [SessionState]) {
        scene.apply(waiting, removeAfterHours: removeHours, reduceMotion: reduceMotion)
        #if DEBUG
            DebugRender.scheduleWaitingRoomRender(of: scene)
        #endif
    }

    private func header(_ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Waiting room").font(.title3.weight(.semibold))
            Text("待合室 · 2F").font(.callout).foregroundStyle(Theme.textMuted)
            Spacer()
            Text(count == 1 ? "1 waiting" : "\(count) waiting").font(.callout).foregroundStyle(Theme.textMuted)
        }
    }

    /// Who moves here and when they leave; the same settings as Settings → General → Office.
    private var rules: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                "Move quiet sessions here",
                isOn: Binding(
                    get: { waitHours > 0 }, set: { waitHours = $0 ? WaitingRoom.defaultHours : 0 }))
            if waitHours > 0 {
                Stepper(value: $waitHours, in: WaitingRoom.hours) {
                    LabeledContent("After", value: "\(waitHours) h quiet")
                }
                Toggle(
                    "Remove them after a while here",
                    isOn: Binding(
                        get: { removeHours > 0 }, set: { removeHours = $0 ? WaitingRoom.defaultRemoveHours : 0 }))
                if removeHours > 0 {
                    Stepper(value: $removeHours, in: WaitingRoom.removeHours, step: 6) {
                        LabeledContent("After", value: "\(removeHours) h here")
                    }
                }
            }
            Text(
                "Quiet means idle, napping, or idle with an open pull request. Any activity brings a session "
                    + "back to the office. Removed sessions reappear when they're active again."
            )
            .font(.caption).foregroundStyle(Theme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func list(_ waiting: [SessionState]) -> some View {
        if waiting.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("No one is waiting").font(.callout)
                Text(
                    waitHours > 0
                        ? "Sessions quiet for \(waitHours) h come here." : "The waiting room is off."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(waiting) { session in
                        HStack(spacing: 8) {
                            SessionRow(
                                session: session, paths: store.paths, since: session.idleStartedAt,
                                onFocus: { panel.interaction.focus(session) },
                                onClose: panel.interaction.canClose(session)
                                    ? { panel.interaction.close(session) } : nil)
                            if let leaves = leavesIn(session) {
                                Text(leaves).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textMuted)
                                    .frame(width: 84, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
        if store.snapshot.removedFromWaitingRoom > 0 {
            Text("\(store.snapshot.removedFromWaitingRoom) removed after \(removeHours) h here")
                .font(.caption).foregroundStyle(Theme.textMuted)
        }
    }

    /// "leaves in 34 h": when this session will be removed from the waiting room.
    private func leavesIn(_ session: SessionState) -> String? {
        guard waitHours > 0, removeHours > 0, let start = session.idleStartedAt else { return nil }
        let removeAt = start.addingTimeInterval(TimeInterval(waitHours + removeHours) * 3600)
        let hours = Int((removeAt.timeIntervalSince(store.snapshot.generatedAt) / 3600).rounded(.up))
        return hours <= 1 ? "leaves within 1 h" : "leaves in \(hours) h"
    }
}

/// The Waiting Room window's scene id.
enum WaitingRoomWindow {
    static let id = "waiting-room"
}
