import SwiftUI
import WatchKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim
    @State private var settingsOpen = false
    /// When the hand-over celebration began (nil when none is playing).
    @State private var celebration: Date?
    /// The delivery whose celebration already played, so Home reappearing does not replay it.
    @State private var celebratedAt: Date?

    /// A little smaller while a pill is up, so the pill can sit below the system clock and everything still fits.
    private var orbSize: CGFloat { compact ? (hasPill ? 68 : 84) : (hasPill ? 92 : 104) }
    private var hasPill: Bool { model.waitingCount > 0 || model.currentAsk != nil || unread > 0 }

    /// 41/42 mm watches: the orbiters sit closer so they stay inside the screen.
    private var compact: Bool { WKInterfaceDevice.current().screenBounds.width < 190 }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // Below the system clock, which otherwise sits on top of the pill's right end.
                pill.padding(.top, ScreenEdges.belowClock)
                Spacer(minLength: 0)
                orbStage
                    .overlay(alignment: .trailing) { repliesCue }
                Text("Toque e fale")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.top, 6)
                    // Hangs under "Toque e fale" without taking layout space, so Home looks the same without it.
                    .overlay(alignment: .bottom) {
                        Text(voiceTargetLine ?? " ")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                            .opacity(voiceTargetLine == nil ? 0 : 1)
                            .accessibilityHidden(voiceTargetLine == nil)
                            .lineLimit(1)
                            .fixedSize()
                            .offset(y: 14)
                    }
                Spacer(minLength: 0)
                // Hidden on small watches when the "esperando você" pill is up, so the footer never gets pushed off.
                if !(compact && hasPill) {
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
        .containerBackground(.clear, for: .tabView)
        .sheet(isPresented: $settingsOpen) { SettingsView().nightInkRoot().debugWristDown() }
        .task(id: model.lastDelivery?.at) { await celebrateDelivery() }
    }

    /// Plays the celebration for a delivery that is less than 8 s old, then clears it (cancellation-safe).
    private func celebrateDelivery() async {
        guard let delivery = model.lastDelivery, Date().timeIntervalSince(delivery.at) < 8, delivery.at != celebratedAt else { return }
        celebratedAt = delivery.at
        let start = Date()
        celebration = start
        model.homeRustle = start.addingTimeInterval(0.8)
        // Also clears when the page is swiped away mid-celebration (the sleep ends early on cancel),
        // but never clears a newer celebration that has already started.
        try? await Task.sleep(for: .seconds(3))
        if celebration == start { celebration = nil }
    }

    /// "com Nina" when speech always goes to one agent that still exists; nil otherwise.
    private var voiceTargetLine: String? {
        guard let id = AppSettings.shared.fixedAgentId, let agent = model.agent(id), agent.id == id else { return nil }
        return "com " + agent.name
    }

    private var unread: Int { model.state?.replies.unread ?? 0 }

    @ViewBuilder private var pill: some View {
        let waiting = model.state?.waitingAgents ?? []
        if model.waitingCount > 0 {
            Button { model.openPending() } label: {
                HStack(spacing: 6) {
                    HStack(spacing: -8) {
                        ForEach(Array(waiting.prefix(3))) { agent in
                            AvatarView(definition: agent.avatar, color: agent.tint, state: .waiting, size: 22)
                        }
                    }
                    Text("\(model.waitingCount) esperando você")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(dim ? NightInk.ember : Color.primary)
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .tucanoGlass()
                .overlay { if dim { Capsule().stroke(NightInk.ember, lineWidth: 1) } }
            }
            .buttonStyle(.plain)
        } else if let ask = model.currentAsk {
            // Something the person asked is being worked on: more useful than "N respostas novas".
            AskPill(ask: ask, agent: model.agent(ask.agentId))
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

    private var tucaMode: TucaMode {
        if model.connection == .offline { return .offline }
        if celebration != nil { return .delivered }
        return model.waitingCount == 0 && model.currentAsk == nil ? .idle : .waiting
    }

    /// The toucan with the working agents orbiting it: those on the far half of the orbit pass behind, the rest in front.
    private var orbStage: some View {
        let working = Array((model.state?.workingAgents ?? []).prefix(4))
        let rx: Double = compact ? 56 : 70
        let ry: Double = compact ? 50 : 60
        let still = reduceMotion || dim
        let size = Double(orbSize)
        let eye = CGPoint(x: (79.5 - 100) / 200 * size, y: (95 - 100) / 200 * size)
        let beak = CGPoint(x: (186.4 - 100) / 200 * size, y: (112.8 - 100) / 200 * size)
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still || (working.isEmpty && celebration == nil))) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            let angles = working.indices.map { Double($0) / Double(max(working.count, 1)) * 2 * .pi + t * 0.35 + 0.6 }
            let offsets = angles.map { CGPoint(x: cos($0) * rx, y: sin($0) * ry) }
            let since = celebration.map { context.date.timeIntervalSince($0) }
            let target = working.firstIndex { $0.id == model.lastDelivery?.agentId }
            ZStack {
                ForEach(Array(working.enumerated()), id: \.element.id) { index, agent in
                    let angle = angles[index]
                    orbiter(agent, offset: offsets[index], scale: 1 + 0.08 * sin(angle),
                            pop: popScale(since: since, isTarget: index == target))
                        .opacity(dim ? 1 : 0.78 + 0.22 * (sin(angle) + 1) / 2)
                        .zIndex(sin(angle) < 0 ? 0 : 2)
                        .allowsHitTesting(false)
                }
                Button {
                    model.startListening(.command(agentId: nil))
                } label: {
                    Tuca(mode: tucaMode, gaze: gaze(t: t, offsets: offsets, eye: eye),
                         halo: ForestPalette.halo(at: context.date, wristDown: dim))
                        .frame(width: orbSize, height: orbSize)
                }
                .buttonStyle(.plain)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Falar com o Tuca")
                .zIndex(1)
                if !still, let since, let target, since > 0.5, since < 1.2 {
                    spark(q: (since - 0.5) / 0.7, from: beak, to: offsets[target])
                        .zIndex(3)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: orbSize)
        .frame(maxWidth: .infinity)
    }

    private func orbiter(_ agent: WatchAgent, offset: CGPoint, scale: Double, pop: Double = 1) -> some View {
        AvatarView(definition: agent.avatar, color: agent.tint, state: .working, size: 32)
            .scaleEffect(scale * pop)
            .offset(x: offset.x, y: offset.y)
    }

    /// 1.22x pop on the receiving avatar between 1.2 s and 1.5 s after the celebration begins.
    private func popScale(since: Double?, isTarget: Bool) -> Double {
        guard isTarget, !(reduceMotion || dim), let since, since > 1.2, since < 1.5 else { return 1 }
        return 1 + 0.22 * sin(.pi * (since - 1.2) / 0.3)
    }

    /// A cream spark that flies from the beak to the receiving agent along a small arc.
    private func spark(q: Double, from: CGPoint, to: CGPoint) -> some View {
        let e = q * q * (3 - 2 * q)
        let control = CGPoint(x: (from.x + to.x) / 2 + 10, y: (from.y + to.y) / 2 - 26)
        let u = 1 - e
        let x = u * u * from.x + 2 * u * e * control.x + e * e * to.x
        let y = u * u * from.y + 2 * u * e * control.y + e * e * to.y
        return Circle()
            .fill(dim ? NightInk.moon : Color(hex: "#f1ece2"))
            .frame(width: 7, height: 7)
            .shadow(color: dim ? .clear : Color(hex: "#ff8a3d"), radius: dim ? 0 : 4)
            .opacity(sin(.pi * q))
            .offset(x: x, y: y)
    }

    /// Where the toucan looks: toward the pill when someone waits, otherwise at the first working agent
    /// (glancing at the person for 1.6 s out of every 9 s).
    private func gaze(t: Double, offsets: [CGPoint], eye: CGPoint) -> CGVector? {
        if model.waitingCount > 0 || model.currentAsk != nil { return CGVector(dx: 0.2, dy: -1) }
        guard let first = offsets.first else { return nil }
        if t.truncatingRemainder(dividingBy: 9) > 7.4 { return CGVector(dx: 0.1, dy: 0.15) }
        let dx = first.x - eye.x, dy = first.y - eye.y
        let len = max((dx * dx + dy * dy).squareRoot(), 0.001)
        return CGVector(dx: dx / len, dy: dy / len)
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
                    Circle().fill(dim && model.waitingCount > 0 ? NightInk.moon.opacity(0.44) : Color.tucanoOrange).frame(width: 6, height: 6)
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
                ForEach(Array(colors.enumerated()), id: \.offset) { Rectangle().fill(NightInk.line(dim, $0.element, 0.26)) }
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
        return model.waitingCount == 0 ? "Nada esperando você" : ""
    }
}
