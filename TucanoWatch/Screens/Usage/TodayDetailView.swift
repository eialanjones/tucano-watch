import SwiftUI

/// "Hoje em detalhe": the five biggest agents, the rest in one line, the last 7 days and the model mix.
struct TodayDetailView: View {
    let day: WatchUsageDay
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(day.agents.prefix(5))) { row($0) }
                    if day.agents.count > 5 {
                        let rest = day.agents.dropFirst(5)
                        Text("+ \(rest.count) \(rest.count == 1 ? "agente" : "agentes"): \(UsageFormat.tokens(rest.reduce(0) { $0 + $1.tokens }))")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    week
                    if !day.models.isEmpty {
                        Text(day.models.map { "\(UsageFormat.modelName($0.name)) \(UsageFormat.percent($0.share))%" }.joined(separator: " · "))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 4)
            }
            .navigationTitle("Hoje em detalhe")
            .toolbar { UsageCloseToolbar { dismiss() } }
        }
    }

    private func row(_ agent: WatchUsageAgent) -> some View {
        let biggest = max(day.agents.first?.tokens ?? 1, 1)
        return HStack(spacing: 8) {
            AvatarView(definition: agent.avatar, color: Color(hex: agent.color), state: .idle, size: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(agent.name).font(.system(size: 12, weight: .semibold, design: .rounded)).lineLimit(1)
                GeometryReader { proxy in
                    Capsule()
                        .fill(Color(hex: agent.color).opacity(dim ? 0.7 : 1))
                        .frame(width: max(4, proxy.size.width * agent.tokens / biggest))
                }
                .frame(height: 5)
            }
            Text(UsageFormat.tokens(agent.tokens))
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var week: some View {
        let biggest = max(day.week.map(\.tokens).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(day.week.enumerated()), id: \.element.id) { index, bar in
                let isToday = index == day.week.count - 1
                VStack(spacing: 3) {
                    Capsule()
                        .fill(dim ? NightInk.moon.opacity(isToday ? 0.7 : 0.3) : (isToday ? Color.tucanoOrange : Color.white.opacity(0.35)))
                        .frame(height: max(4, 32 * bar.tokens / biggest))
                    Text(UsageFormat.weekdayInitial(bar.start))
                        .font(.system(size: 10, weight: isToday ? .bold : .medium, design: .rounded))
                        .foregroundStyle(dim ? NightInk.moon.opacity(isToday ? 0.9 : 0.5) : (isToday ? Color.tucanoOrange : .secondary))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 50, alignment: .bottom)
    }
}
