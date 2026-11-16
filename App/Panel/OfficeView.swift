import KaishaCore
import SpriteKit
import SwiftUI

/// SwiftUI host for the SpriteKit office plus a small overlay toolbar.
struct OfficeView: View {
    let store: Store
    let scene: OfficeScene
    @Bindable var settings: PanelSettings
    let controller: OfficePanelController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = OfficePanelController.contentSize(scale: settings.scale)
        ZStack(alignment: .topTrailing) {
            SpriteView(scene: scene, preferredFramesPerSecond: 30, options: [.ignoresSiblingOrder])
                .frame(width: size.width, height: size.height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilitySummary)
            toolbar
                .padding(6)
        }
        .frame(width: size.width, height: size.height)
        .background(Theme.surface)
        .onChange(of: store.snapshot, initial: true) { _, snapshot in
            scene.apply(snapshot, reduceMotion: reduceMotion)
            #if DEBUG
                DebugRender.scheduleRender(of: scene)
            #endif
        }
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            if store.snapshot.needsYouCount > 0 {
                Label("\(store.snapshot.needsYouCount)", systemImage: "seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.accent))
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
        }
        .padding(4)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
    }

    private var accessibilitySummary: String {
        let sessions = store.snapshot.allSessions
        guard !sessions.isEmpty else { return "Office: no one's at work yet" }
        return "Office: " + sessions.map { "\($0.name), \($0.activity.label)" }.joined(separator: "; ")
    }
}
