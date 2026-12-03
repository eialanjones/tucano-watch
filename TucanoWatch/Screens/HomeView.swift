import SwiftUI
import WatchKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim
    @State private var settingsOpen = false

    /// A little smaller while a pill is up, so the pill can sit below the system clock and everything still fits.
    private var orbSize: CGFloat { compact ? (hasPill ? 68 : 84) : (hasPill ? 92 : 104) }
    private var hasPill: Bool { !model.pending.isEmpty || unread > 0 }

    /// 41/42 mm watches: the orbiters sit closer so they stay inside the screen.
    private var compact: Bool { WKInterfaceDevice.current().screenBounds.width < 190 }

    var body: some View {
        ZStack {
            TintedBackground(tint: .tucanoOrange, tint2: .auroraFallback)
            VStack(spacing: 0) {
                // Below the system clock, which otherwise sits on top of the pill's right end.
                pill.padding(.top, ScreenEdges.belowClock)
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
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) { repliesCue }
                Text("Toque e fale")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.top, 6)
                Spacer(minLength: 0)
                // Hidden on small watches when the "esperando você" pill is up, so the footer never gets pushed off.
                if !(compact && (!model.pending.isEmpty || unread > 0)) {
                    usageHint
                        .allowsHitTesting(false)
                }
                footer
            }
            .padding(.horizontal, 4)
            // Reaches the physical bottom edge, so the footer follows the same 10 / 8 rule as the docks.
            .padding(.bottom, ScreenEdges.bottom)
            .ignoresSafeArea(edges: .bottom)
        }
        .sheet(isPresented: $settingsOpen) { SettingsView() }
    }

    private var unread: Int { model.state?.replies.unread ?? 0 }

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
        } else if unread > 0 {
            repliesPill
        }
    }

    /// Takes the pill's place when nothing waits on the person but there are replies they have not seen.
    private var repliesPill: some View {
        Button {
            Haptics.click()
            model.homePage = .replies
        } label: {
            HStack(spacing: 6) {
                HStack(spacing: -8) {
                    ForEach(Array(model.unreadReplyAgents.prefix(3))) { agent in
                        AvatarView(definition: agent.avatar, color: agent.tint, state: .done, mood: .happy, size: 22)
                    }
                }
                Text(unread == 1 ? "1 resposta nova" : "\(unread) respostas novas")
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
            IconButton(symbol: "gearshape", label: "Ajustes") { settingsOpen = true }
        }
        .padding(.horizontal, ScreenEdges.side - 4)
    }

    /// Right-edge cue that Respostas lives one swipe to the side; an orange dot marks unread replies.
    private var repliesCue: some View {
        Button {
            Haptics.click()
            model.homePage = .replies
        } label: {
            VStack(spacing: 3) {
                if unread > 0 {
                    Circle().fill(Color.tucanoOrange).frame(width: 6, height: 6)
                }
                Image(systemName: "chevron.compact.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 14, height: 44)
            .contentShape(Capsule())
            .tucanoGlass(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 2)
        .accessibilityLabel(unread > 0 ? "Respostas, \(unread) novas" : "Respostas")
    }

    /// A small cue that the consumption lives above: an up chevron over a sliver in the agents' colors.
    private var usageHint: some View {
        let colors: [Color] = {
            if let agents = model.usage?.day.agents, !agents.isEmpty { return agents.prefix(5).map { Color(hex: $0.color) } }
            let working = (model.state?.workingAgents ?? []).prefix(5).map(\.tint)
            return working.isEmpty ? [.tucanoOrange] : Array(working)
        }()
        return HStack(spacing: 4) {
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            if !compact {
                Text("Consumo")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 0) {
                ForEach(Array(colors.enumerated()), id: \.offset) { Rectangle().fill($0.element) }
            }
            .frame(width: 40, height: 3)
            .clipShape(Capsule())
        }
        .frame(height: 14)
        .accessibilityLabel("Deslize para cima para ver o consumo")
    }

    private var footerText: String {
        if model.connection == .offline { return "Sem conexão · toque pra tentar" }
        if let line = workingLine(model.state?.workingAgents ?? []) { return line }
        return model.pending.isEmpty ? "Nada esperando você" : ""
    }
}
