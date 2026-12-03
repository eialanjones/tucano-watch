import SwiftUI

/// "Hoje": a ring of today's tokens split by agent, how it compares with yesterday, and the top three agents.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var showDetail = false

    private var ringSize: CGFloat { UsageLayout.compact ? 92 : 108 }

    var body: some View {
        ZStack {
            if let day = model.usage?.day {
                loaded(day)
            } else {
                UsageWaiting(failed: model.usageError) { Task { await model.loadUsage() } }
            }
        }
        .containerBackground(.clear, for: .tabView)
        .onChange(of: model.homePage, initial: true) { sync() }
        .onChange(of: model.usage != nil) { sync() }
        .sheet(isPresented: $showDetail) {
            if let day = model.usage?.day { TodayDetailView(day: day).nightInkRoot().debugWristDown() }
        }
    }

    /// The ring draws itself in whenever this page is the one on screen and there is data.
    private func sync() {
        let target: CGFloat = model.homePage == .today && model.usage != nil ? 1 : 0
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { progress = target }
    }

    private func loaded(_ day: WatchUsageDay) -> some View {
        VStack(spacing: 6) {
            Button {
                Haptics.click()
                showDetail = true
            } label: {
                ring(day)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ver o dia em detalhe")
            if day.total > 0 {
                headline(day)
                topThree(day)
            }
        }
        .padding(.horizontal, 6)
    }

    private func ring(_ day: WatchUsageDay) -> some View {
        ZStack {
            DonutRing(slices: Self.slices(day), lineWidth: 12, progress: progress)
            // Solid disc so stars and leaves never pass behind the number.
            Circle()
                .fill(isLuminanceReduced ? NightInk.black : discColor.opacity(0.94))
                .frame(width: ringSize - 24 - 4, height: ringSize - 24 - 4)
            VStack(spacing: 0) {
                if day.total > 0 {
                    let parts = UsageFormat.tokenParts(day.total)
                    // One Text, so the number and its unit shrink together instead of the number being cut.
                    (Text(parts.value).font(.system(size: UsageLayout.compact ? 24 : 26, weight: .heavy, design: .rounded))
                        + Text(parts.unit.isEmpty ? "" : " \(parts.unit)").font(.system(size: 12, weight: .bold, design: .rounded)))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    Text("tokens hoje").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
                    if UsageLayout.compact {
                        Text("\(UsageFormat.dollarsShort(day.apiUsd)) na API")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                    } else {
                        Text(UsageFormat.dollarsShort(day.apiUsd))
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text("na API")
                            .font(.system(size: 8.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                } else {
                    Text("Nenhum token hoje ainda")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(width: ringSize, height: ringSize)
    }

    private var discColor: Color {
        isLuminanceReduced ? ForestPalette.wristDown.near : ForestPalette.at(hour: ForestPalette.hour(of: Date())).near
    }

    private func headline(_ day: WatchUsageDay) -> some View {
        let line = UsageFormat.comparison(total: day.total, sameHourYesterday: day.sameHourYesterday)
        return Group {
            if let lead = line.lead {
                Text("\(Text(lead).foregroundStyle(isLuminanceReduced ? NightInk.moon.opacity(0.95) : Color.tucanoOrange))\(line.rest)")
            } else {
                Text(line.rest)
            }
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
    }

    private func topThree(_ day: WatchUsageDay) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(day.agents.prefix(3))) { agent in
                VStack(spacing: 1) {
                    AvatarView(definition: agent.avatar, color: Color(hex: agent.color), state: .idle, size: 30)
                    Text(agent.name)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(UsageFormat.percent(agent.tokens / day.total))%")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: 52)
            }
        }
    }

    /// The five biggest agents in their own color, everything else in grey "outros".
    static func slices(_ day: WatchUsageDay) -> [DonutSlice] {
        guard day.total > 0 else { return [] }
        let top = Array(day.agents.prefix(5))
        var result = top.enumerated().map { DonutSlice(id: $0.offset, color: Color(hex: $0.element.color), fraction: $0.element.tokens / day.total) }
        let rest = day.total - top.reduce(0) { $0 + $1.tokens }
        if rest > 0 { result.append(DonutSlice(id: 99, color: .white.opacity(0.3), fraction: rest / day.total)) }
        return result
    }
}
