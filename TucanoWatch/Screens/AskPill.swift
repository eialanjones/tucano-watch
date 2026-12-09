import SwiftUI

/// The Home pill while a request is being worked on: "Junior está nisso · 0:48", with a live dot. With the wrist
/// down the clock would only be right once a minute, so it says "há 2 min" instead, all in moonlight ink.
struct AskPill: View {
    let ask: WatchAsk
    let agent: WatchAgent?
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        HStack(spacing: 6) {
            AvatarView(definition: agent?.avatar, color: agent?.tint ?? .tucanoOrange, state: .working, size: 22)
            Text("\(agent?.name ?? "O agente") está nisso")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(0.6)
            TimelineView(.periodic(from: .now, by: dim ? 60 : 1)) { context in
                let seconds = max(0, Int(context.date.timeIntervalSince(ask.date)))
                HStack(spacing: 4) {
                    Circle()
                        .fill(dim ? NightInk.moon : Color.tucanoOrange)
                        .frame(width: 6, height: 6)
                        .opacity(dim || seconds % 2 == 0 ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.5), value: seconds % 2)
                    Text(Self.elapsed(seconds, dim: dim))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            // The timer keeps its width first: the agent name gives way on a small screen.
            .layoutPriority(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .tucanoGlass()
        .accessibilityElement(children: .combine)
    }

    private static func elapsed(_ seconds: Int, dim: Bool) -> String {
        if dim { return seconds < 60 ? "agora" : "há \(seconds / 60) min" }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
