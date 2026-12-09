import SwiftUI
import WidgetKit

struct RepliesEntry: TimelineEntry {
    let date: Date
    let state: WatchState?

    var summary: WatchRepliesSummary { state?.replies ?? .empty }
    var unread: Int { summary.unread }

    /// The newest request still being worked on. One older than 20 minutes is not trusted: the saved state is stale.
    var working: WatchAsk? {
        state?.asks?
            .filter { $0.state == .working && date.timeIntervalSince($0.date) < 20 * 60 }
            .max { $0.at < $1.at }
    }

    /// Pushes the widget up in the Smart Stack while there are replies the person has not seen,
    /// and a little while a request is being worked on.
    var relevance: TimelineEntryRelevance? {
        TimelineEntryRelevance(score: unread > 0 ? 100 : (working != nil ? 60 : 0))
    }
}

struct RepliesProvider: TimelineProvider {
    func placeholder(in context: Context) -> RepliesEntry {
        RepliesEntry(date: .now, state: SharedStore.load()?.state)
    }

    func getSnapshot(in context: Context, completion: @escaping (RepliesEntry) -> Void) {
        completion(RepliesEntry(date: .now, state: SharedStore.load()?.state))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RepliesEntry>) -> Void) {
        let entry = RepliesEntry(date: .now, state: SharedStore.load()?.state)
        completion(Timeline(entries: [entry], policy: .after(Date(timeIntervalSinceNow: 15 * 60))))
    }
}

struct RepliesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "replies", provider: RepliesProvider()) { entry in
            RepliesWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
                .widgetURL(URL(string: "tucano://replies"))
        }
        .configurationDisplayName("Respostas")
        .description("Respostas novas dos seus agentes.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

struct RepliesWidgetView: View {
    let entry: RepliesEntry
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
                .stroke(entry.unread > 0 ? Color.tucanoOrange : Color.secondary.opacity(0.4), lineWidth: 3)
                .padding(2)
            Text(countText)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .widgetAccentable()
    }

    /// "99+" keeps the count inside the small faces.
    private var countText: String { entry.unread > 99 ? "99+" : "\(entry.unread)" }

    @ViewBuilder private var rectangular: some View {
        if let latest = entry.summary.latest, entry.unread > 0 {
            let agent = entry.state?.agent(latest.agentId)
            HStack(alignment: .top, spacing: 6) {
                AvatarView(definition: agent?.avatar, color: agent?.tint ?? .tucanoOrange, state: .idle, mood: .happy, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(agent?.name ?? "Agente") · \(latest.timeText)")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .widgetAccentable()
                    Text(latest.lead)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if entry.unread > 1 {
                        Text("+\(entry.unread - 1) \(entry.unread == 2 ? "nova" : "novas")")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let ask = entry.working {
            // Waiting for an answer: only the agent and the time are shown, never what was asked.
            let agent = entry.state?.agent(ask.agentId)
            HStack(alignment: .top, spacing: 6) {
                AvatarView(definition: agent?.avatar, color: agent?.tint ?? .tucanoOrange, state: .working, size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(agent?.name ?? "O agente") está nisso")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .widgetAccentable()
                    Text("desde \(ReplyClock.hhmm(ask.date))")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("Respostas em dia")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .widgetAccentable()
                Text("Nada novo dos seus agentes.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var corner: some View {
        Text(countText)
            .font(.system(size: 22, weight: .heavy, design: .rounded))
            .widgetCurvesContent()
            .widgetLabel(entry.unread > 0 ? (entry.unread == 1 ? "resposta nova" : "respostas novas") : "respostas em dia")
            .widgetAccentable()
    }

    private var inline: some View {
        Label(
            entry.unread > 0 ? (entry.unread == 1 ? "1 resposta nova" : "\(entry.unread) respostas novas") : "Respostas em dia",
            systemImage: "bubble.left.fill"
        )
    }
}
