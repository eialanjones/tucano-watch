import SwiftUI
import WatchKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim

    private let orbSize: CGFloat = 104

    /// 41/42 mm watches: the orbiters sit closer so they stay inside the screen.
    private var compact: Bool { WKInterfaceDevice.current().screenBounds.width < 190 }

    var body: some View {
        ZStack {
            TintedBackground(tint: .tucanoOrange, tint2: .auroraFallback)
            VStack(spacing: 0) {
                pill
                Spacer(minLength: 0)
                ZStack {
                    orbiters
                    Button {
                        model.startListening(.command(agentId: nil))
                    } label: {
                        Orb(level: 0, listening: false).frame(width: orbSize, height: orbSize)
                    }
                    .buttonStyle(.plain)
                    .handGestureShortcut(.primaryAction)
                    .accessibilityLabel("Falar com um agente")
                }
                .frame(height: orbSize)
                Text("Toque e fale")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.top, 6)
                Spacer(minLength: 0)
                footer
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder private var pill: some View {
        let waiting = model.state?.waitingAgents ?? []
        if !model.pending.isEmpty {
            Button { model.openPending() } label: {
                HStack(spacing: 6) {
                    HStack(spacing: -8) {
                        ForEach(Array(waiting.prefix(3))) { agent in
                            AvatarView(definition: agent.avatar, color: agent.tint, state: .waiting, size: 22)
                        }
                    }
                    Text("\(model.pending.count) esperando você")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .tucanoGlass()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var orbiters: some View {
        let working = Array((model.state?.workingAgents ?? []).prefix(4))
        let rx: Double = compact ? 56 : 70
        let ry: Double = compact ? 50 : 60
        TimelineView(.animation(paused: reduceMotion || dim)) { context in
            let t = (reduceMotion || dim) ? 0 : context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Array(working.enumerated()), id: \.element.id) { index, agent in
                    let angle = Double(index) / Double(max(working.count, 1)) * 2 * .pi + t * 0.35 + 0.6
                    AvatarView(definition: agent.avatar, color: agent.tint, state: .working, size: 32)
                        .offset(x: cos(angle) * rx, y: sin(angle) * ry)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Button { model.screen = .compose(draft: "", agentId: model.tuca?.id) } label: {
                Text("Aa")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
                    .tucanoGlass(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Escrever")
            Text(footerText)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .onTapGesture {
                    if model.connection == .offline { Task { await model.retryConnection() } }
                }
            Color.clear.frame(width: 40, height: 40)
        }
    }

    private var footerText: String {
        if model.connection == .offline { return "Sem conexão · toque pra tentar" }
        if let line = workingLine(model.state?.workingAgents ?? []) { return line }
        return model.pending.isEmpty ? "Nada esperando você" : ""
    }
}
