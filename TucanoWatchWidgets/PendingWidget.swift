import SwiftUI
import WidgetKit

struct PendingEntry: TimelineEntry {
    let date: Date
    let state: WatchState?
    /// The attention total the app wrote for the widgets, when there is one.
    let attentionTotal: Int? = SharedStore.loadAttention()?.total

    /// What waits on the person: the attention total, else the pending items the app knows how to open.
    var count: Int {
        if let attentionTotal { return attentionTotal }
        return (state?.pending ?? []).filter { item in
            if case .unknown = item { return false }
            return true
        }.count
    }

    /// Pushes the widget up in the Smart Stack while something waits on the person.
    var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: count > 0 ? 100 : 0)
    }
}

struct PendingProvider: TimelineProvider {
    func placeholder(in context: Context) -> PendingEntry {
        PendingEntry(date: .now, state: SharedStore.load()?.state)
    }

    func getSnapshot(in context: Context, completion: @escaping (PendingEntry) -> Void) {
        completion(PendingEntry(date: .now, state: SharedStore.load()?.state))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PendingEntry>) -> Void) {
        let entry = PendingEntry(date: .now, state: SharedStore.load()?.state)
        completion(Timeline(entries: [entry], policy: .after(Date(timeIntervalSinceNow: 15 * 60))))
    }
}

struct PendingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pending", provider: PendingProvider()) { entry in
            PendingWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Esperando você")
        .description("Quantos agentes esperam por você.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

struct PendingWidgetView: View {
    let entry: PendingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryCorner: corner
        default: inline
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle()
                .stroke(entry.count > 0 ? Color.tucanoOrange : Color.secondary.opacity(0.4), lineWidth: 3)
                .padding(2)
            Text("\(entry.count)")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
        }
        .widgetAccentable()
    }

    private var rectangular: some View {
        let waiting = entry.state?.waitingAgents ?? []
        return VStack(alignment: .leading, spacing: 2) {
            if !waiting.isEmpty {
                HStack(spacing: -6) {
                    ForEach(Array(waiting.prefix(3))) { agent in
                        AvatarView(definition: agent.avatar, color: agent.tint, state: .idle, size: 22)
                    }
                }
            }
            Text(entry.count > 0 ? "\(entry.count) esperando você" : "Nada esperando você")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .widgetAccentable()
            if let line = workingLine(entry.state?.workingAgents ?? []) {
                Text(line)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var corner: some View {
        Text("\(entry.count)")
            .font(.system(size: 22, weight: .heavy, design: .rounded))
            .widgetCurvesContent()
            .widgetLabel(entry.count > 0 ? "esperando você" : "nada esperando")
            .widgetAccentable()
    }

    private var inline: some View {
        Label(entry.count > 0 ? "\(entry.count) esperando você" : "Nada esperando você", systemImage: "bell.fill")
    }
}
