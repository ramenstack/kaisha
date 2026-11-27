import KaishaCore
import SpriteKit
import SwiftUI

/// SwiftUI host for the SpriteKit office plus a small overlay toolbar.
struct OfficeView: View {
    let store: Store
    let scene: OfficeScene
    @Bindable var settings: PanelSettings
    let controller: OfficePanelController
    let interaction: OfficeInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var points: [String: CGPoint] = [:]
    @FocusState private var focused: Bool

    var body: some View {
        let size = OfficePanelController.contentSize(scale: settings.scale)
        let seated = store.snapshot.seated
        ZStack(alignment: .topTrailing) {
            SpriteView(scene: scene, preferredFramesPerSecond: 30, options: [.ignoresSiblingOrder])
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(true)
                .onTapGesture {
                    // Take keyboard focus (arrow keys, Return, Space) without activating the app.
                    controller.makeKey()
                    focused = true
                }
            HotspotLayer(
                sessions: seated, points: points, scale: CGFloat(settings.scale), interaction: interaction,
                paths: store.paths
            ) {
                controller.makeKey()
                focused = true
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(accessibilitySummary)
            toolbar
                .padding(6)
            if let toast = interaction.toast {
                Text(toast)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(Theme.surfaceRaised))
                    .overlay(Capsule().stroke(Theme.border))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Theme.surface)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .upArrow]) { _ in
            interaction.moveSelection(by: -1, in: seated)
            return .handled
        }
        .onKeyPress(keys: [.rightArrow, .downArrow]) { _ in
            interaction.moveSelection(by: 1, in: seated)
            return .handled
        }
        .onKeyPress(.return) {
            guard let session = seated.first(where: { $0.id == interaction.selectedId }) else { return .ignored }
            interaction.focus(session)
            return .handled
        }
        .onKeyPress(.space) {
            interaction.cardId = interaction.cardId == nil ? interaction.selectedId : nil
            return .handled
        }
        .onKeyPress(.escape) {
            interaction.cardId = nil
            return .handled
        }
        .onChange(of: store.snapshot, initial: true) { _, snapshot in
            scene.apply(snapshot, reduceMotion: effectiveReduceMotion, displayName: interaction.displayName)
            points = Dictionary(uniqueKeysWithValues: scene.hotspots().map { ($0.id, $0.point) })
            #if DEBUG
                DebugRender.scheduleRender(of: scene)
            #endif
        }
    }

    private var effectiveReduceMotion: Bool {
        #if DEBUG
            return reduceMotion || DebugRender.forceReduceMotion
        #else
            return reduceMotion
        #endif
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            if store.snapshot.needsYouCount > 0 {
                Label("\(store.snapshot.needsYouCount)", systemImage: "seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.accentFill))
                    .accessibilityLabel("\(store.snapshot.needsYouCount) need you")
            }
            Picker("Scale", selection: $settings.scale) {
                Text("1×").tag(1)
                Text("2×").tag(2)
                Text("3×").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .controlSize(.mini)
            Toggle(isOn: $settings.alwaysOnTop) {
                Image(systemName: settings.alwaysOnTop ? "pin.fill" : "pin")
            }
            .toggleStyle(.button)
            .controlSize(.mini)
            .help("Keep the office on top of other windows")
            Button {
                SettingsRouter.shared.openWaitingRoom()
            } label: {
                Label(
                    store.snapshot.waitingRoom.isEmpty ? "" : "\(store.snapshot.waitingRoom.count)",
                    systemImage: "chair.lounge")
            }
            .controlSize(.mini)
            .help("Open the waiting room (待合室)")
            .accessibilityLabel("Waiting room, \(store.snapshot.waitingRoom.count) waiting")
        }
        .padding(4)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
    }

    private var accessibilitySummary: String {
        let sessions = store.snapshot.atWork
        let waiting = store.snapshot.waitingRoom.count
        let room = waiting > 0 ? "; \(waiting) in the waiting room" : ""
        guard !sessions.isEmpty else {
            return waiting > 0 ? "Office: everyone is in the waiting room" : "Office: no one's at work yet"
        }
        return "Office: " + sessions.map { "\($0.name), \($0.activity.label)" }.joined(separator: "; ") + room
    }
}
