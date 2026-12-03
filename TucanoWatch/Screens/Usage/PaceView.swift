import SwiftUI

/// "Ritmo": can the subscriptions last until they reset? An arc for the chosen window (week or 5 hours),
/// a line about which account to use first, and one small ring per account.
struct PaceView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim
    @State private var minutes: Double = UsageWindowLength.week
    @State private var drawn: Double = 0
    @State private var openLogin: WatchUsageLogin?

    /// What the arc shows for one window length.
    struct Source {
        let used: Double
        let pace: Double
        let firstResetAt: Double
    }

    var body: some View {
        ZStack {
            if let usage = model.usage {
                loaded(usage.pace)
            } else {
                UsageWaiting(failed: model.usageError) { Task { await model.loadUsage() } }
            }
        }
        .containerBackground(.clear, for: .tabView)
        .onChange(of: model.homePage, initial: true) { sync() }
        .onChange(of: model.usage != nil) { sync() }
        .sheet(item: $openLogin) { AccountDetailView(login: $0).nightInkRoot().debugWristDown() }
    }

    private func sync() {
        let target: Double = model.homePage == .pace && model.usage != nil ? 1 : 0
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { drawn = target }
    }

    // MARK: Data

    /// The summed accounts; with a single reporting account, that account's own window (no sum).
    /// Shared with the Home deck's arrival haptic, so both show the same over/ok decision.
    static func source(_ length: Double, _ pace: WatchUsagePace) -> Source? {
        if let w = pace.windows.first(where: { $0.minutes == length }) {
            return Source(used: w.used, pace: w.pace, firstResetAt: w.firstResetAt)
        }
        guard pace.windows.isEmpty else { return nil }
        let reporting = pace.logins.filter { $0.week != nil || $0.short != nil }
        guard reporting.count == 1, let w = reporting[0].window(minutes: length) else { return nil }
        return Source(used: w.used, pace: w.pace, firstResetAt: w.resetsAt)
    }

    // MARK: Views

    @ViewBuilder private func loaded(_ pace: WatchUsagePace) -> some View {
        let lengths = [UsageWindowLength.week, UsageWindowLength.session].filter { Self.source($0, pace) != nil }
        let length = lengths.contains(minutes) ? minutes : lengths.first
        if let length, let src = Self.source(length, pace) {
            GeometryReader { proxy in
                let side = min(UsageLayout.compact ? 92 : 108, proxy.size.height * 0.40)
                VStack(spacing: 3) {
                    if lengths.count > 1 { tabs(selected: length) }
                    gauge(src, side: side)
                    pill(PaceReading(used: src.used, pace: src.pace))
                    hook(pace, src, length: length)
                    accounts(pace, length: length)
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            Text("O Tucano ainda não leu os limites das contas")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
        }
    }

    private func tabs(selected: Double) -> some View {
        HStack(spacing: 2) {
            tab("Semana", UsageWindowLength.week, selected)
            tab("5 horas", UsageWindowLength.session, selected)
        }
        .padding(2)
        .background(Capsule().fill(dim ? Color.clear : Color.white.opacity(0.1)))
        .frame(height: 22)
        .padding(.horizontal, 10)
    }

    private func tab(_ title: String, _ length: Double, _ selected: Double) -> some View {
        Button {
            Haptics.click()
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { minutes = length }
        } label: {
            tabLabel(title, selected: selected == length)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(selected == length && !dim ? Color.white.opacity(0.22) : .clear))
                .overlay {
                    if dim && selected == length {
                        Capsule().strokeBorder(NightInk.moon.opacity(0.17), lineWidth: 0.8)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    /// Wrist down, the selected tab is brighter than the others (the outline marks it); day keeps the default ink.
    @ViewBuilder private func tabLabel(_ title: String, selected: Bool) -> some View {
        if dim {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(NightInk.moon.opacity(selected ? 0.8 : 0.44))
        } else {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
        }
    }

    private func gauge(_ src: Source, side: CGFloat) -> some View {
        let reading = PaceReading(used: src.used, pace: src.pace)
        return ZStack(alignment: .top) {
            ArcGauge(used: src.used, pace: src.pace, drawn: drawn)
                .frame(width: side, height: side)
                .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: src.used)
            VStack(spacing: 0) {
                Text(reading.headline)
                    .font(.system(size: side * 0.24, weight: .heavy, design: .rounded))
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .minimumScaleFactor(0.7)
                Text(reading.caption)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: side * 0.8)
            .padding(.top, side * 0.2)
        }
        .frame(width: side, height: side * 0.86, alignment: .top)
        .accessibilityElement(children: .combine)
    }

    private func pill(_ reading: PaceReading) -> some View {
        Text(reading.isOver ? reading.pill : "✓ \(reading.pill)")
            .font(.system(size: 9.5, weight: .bold, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(dim ? Color.clear : (reading.isOver ? Color.tucanoRisk : Color.tucanoGreen).opacity(0.28)))
            .foregroundStyle(dim ? (reading.isOver ? NightInk.ember : NightInk.moon.opacity(0.62)) : (reading.isOver ? Color.tucanoRisk : Color.tucanoGreen))
    }

    @ViewBuilder private func hook(_ pace: WatchUsagePace, _ src: Source, length: Double) -> some View {
        Group {
            if let spare = pace.spare, length == UsageWindowLength.week {
                Text("\(Text(spare.name).bold()) \(UsageFormat.resetSentence(spare.resetsAt)) com \(UsageFormat.percent(spare.left))% sobrando. O Tucano usa ela primeiro.")
            } else if src.firstResetAt > 0 {
                Text(resetLine(src, pace, length: length))
            }
        }
        .font(.system(size: 10, weight: .medium, design: .rounded))
        .multilineTextAlignment(.center)
        .foregroundStyle(.secondary)
        .lineLimit(2)
        .minimumScaleFactor(0.85)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }

    /// "1ª conta" only when the Semana tab sums 2+ accounts; the 5 h tab names the window; one account stands alone.
    private func resetLine(_ src: Source, _ pace: WatchUsagePace, length: Double) -> String {
        let when = UsageFormat.resetSentence(src.firstResetAt)
        let zera = when.prefix(1).uppercased() + when.dropFirst()
        if length == UsageWindowLength.session { return "Sessão de 5 horas. \(zera)" }
        let reporting = pace.logins.filter { $0.week != nil || $0.short != nil }.count
        let summed = pace.windows.contains { $0.minutes == length }
        return summed && reporting >= 2 ? "1ª conta \(when)" : zera
    }

    @ViewBuilder private func accounts(_ pace: WatchUsagePace, length: Double) -> some View {
        let logins = Array(pace.logins.prefix(5))
        if !logins.isEmpty {
            HStack(alignment: .top, spacing: 2) {
                ForEach(logins) { login in
                    AccountCell(
                        login: login, length: length, drawn: drawn,
                        isSpare: length == UsageWindowLength.week && pace.spare?.loginId == login.id
                    ) {
                        Haptics.click()
                        openLogin = login
                    }
                }
            }
            .padding(.horizontal, 10)
        }
    }
}
