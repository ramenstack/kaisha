import KaishaCore
import SwiftUI
import WidgetKit

@main
struct KaishaWidgetBundle: WidgetBundle {
    var body: some Widget {
        KaishaOfficeWidget()
    }
}

/// Kaisha Office widget (FR-27): small, medium and large, from the app's App Group snapshot.
struct KaishaOfficeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KaishaOffice", provider: OfficeProvider()) { entry in
            OfficeWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Kaisha Office")
        .description("Who needs you, what everyone's doing, and your plan limits.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct OfficeWidgetView: View {
    let entry: OfficeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot = entry.snapshot {
            switch family {
            case .systemLarge: LargeOfficeView(snapshot: snapshot)
            case .systemMedium: MediumOfficeView(snapshot: snapshot)
            default: SmallOfficeView(snapshot: snapshot)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("会社").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text("Open Kaisha to start").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .widgetURL(URL(string: "kaisha://open"))
        }
    }
}
