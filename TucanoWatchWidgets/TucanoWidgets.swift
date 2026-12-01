import SwiftUI
import WidgetKit

// PLACEHOLDER — replaced by the app front (B).
struct PlaceholderEntry: TimelineEntry { let date: Date }

struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaceholderEntry { PlaceholderEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (PlaceholderEntry) -> Void) { completion(PlaceholderEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PlaceholderEntry>) -> Void) { completion(Timeline(entries: [PlaceholderEntry(date: .now)], policy: .never)) }
}

@main
struct TucanoWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pending", provider: PlaceholderProvider()) { _ in Text("0") }
            .supportedFamilies([.accessoryCircular])
    }
}
