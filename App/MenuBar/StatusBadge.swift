import KaishaCore
import SwiftUI

/// Menu bar label: office icon plus the needs-you count when non-zero (PRD FR-21).
struct StatusBadge: View {
    let store: Store

    var body: some View {
        let count = store.snapshot.needsYouCount
        HStack(spacing: 3) {
            Image(systemName: count > 0 ? "building.2.fill" : "building.2")
            if count > 0 {
                Text("\(count)").monospacedDigit()
            }
        }
        .accessibilityLabel(count > 0 ? "Kaisha: \(count) need you" : "Kaisha")
    }
}
