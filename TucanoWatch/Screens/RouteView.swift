import SwiftUI

struct RouteView: View {
    let plan: RoutePlan
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(plan.agentId) ?? model.tuca }
    private var tint: Color { agent?.tint ?? .tucanoOrange }
    private var destination: String {
        guard plan.agentId != nil, let name = agent?.name else { return "Para o Tuca" }
        return "Para " + name
    }

    /// Why the words go there; nothing for the Tuca by default.
    private var reason: String? {
        switch plan.by {
        case "name": "você disse o nome"
        case "router": plan.via.map { "escolhido pelo \($0)" } ?? "escolha automática"
        case "choice": "seu padrão nos Ajustes"
        default: nil
        }
    }

    var body: some View {
        ZStack {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 6) {
                    ZStack {
                        CountdownRing(tint: dim ? NightInk.moon.opacity(0.8) : tint.opacity(0.9), lineWidth: 3)
                        AvatarView(definition: agent?.avatar, color: tint, state: .idle, mood: .happy, size: 54)
                    }
                    .frame(width: 76, height: 76)
                    StaggeredWords(text: plan.text)
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 5) {
                        Circle().fill(dim ? NightInk.moon : tint).frame(width: 7, height: 7)
                        Text(destination)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .tucanoGlass()
                    if let reason {
                        Text(reason)
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text("Vai em 3 segundos · toque pra cancelar")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.click()
            // Nothing is lost: the words go back into Compose, to the same agent.
            model.showNotice("Cancelado")
            model.screen = .compose(draft: plan.text, agentId: plan.agentId, replyTo: plan.replyTo)
        }
        .task {
            Haptics.start()
            try? await Task.sleep(for: .seconds(cancelWindow))
            if !Task.isCancelled { await model.say(plan.text, agentId: plan.agentId, replyTo: plan.replyTo) }
        }
    }
}

/// "Junior pegou": the request in quotes, the Tuca flying off up and to the right along a dotted trail, and a
/// reassurance that the wrist can go down. Goes back Home by itself after 2.5 s.
struct SentView: View {
    let agentId: String?
    let asked: String
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim
    @State private var start = Date()

    private var agent: WatchAgent? { model.agent(agentId) ?? model.tuca }

    /// The flight lasts this long; the screen stays a little longer so the end can be read.
    private static let flight = 1.5

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint)
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .working, size: 20)
                    Text("\(agent?.name ?? "O agente") pegou")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.top, ScreenEdges.belowClock)
                Text("“\(asked)”")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .nightPrivate()
                trail
                Text("Pode baixar o pulso.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                Text("Eu te chamo.")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
            }
            .padding(.horizontal, 10)
            .padding(.bottom, ScreenEdges.bottom)
        }
        .task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { model.screen = .home }
        }
    }

    /// The dotted trail grows as the Tuca flies along it; without motion (or with the wrist down) it is all there.
    private var trail: some View {
        let still = reduceMotion || dim
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let raw = still ? 1 : min(1, context.date.timeIntervalSince(start) / Self.flight)
            let q = raw * raw * (3 - 2 * raw)
            GeometryReader { proxy in
                let from = CGPoint(x: 10, y: proxy.size.height - 6)
                let to = CGPoint(x: proxy.size.width - 22, y: 12)
                let control = CGPoint(x: proxy.size.width * 0.55, y: proxy.size.height - 2)
                let point = Self.point(q, from, control, to)
                ZStack {
                    Path { path in
                        path.move(to: from)
                        path.addQuadCurve(to: to, control: control)
                    }
                    .trim(from: 0, to: q)
                    .stroke(dim ? NightInk.moon.opacity(0.5) : Color.white.opacity(0.8),
                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [1, 6]))
                    Tuca(mode: .flying, gaze: CGVector(dx: 0.6, dy: -0.5))
                        .frame(width: 36, height: 36)
                        .position(point)
                        .opacity(still ? 1 : min(1, 3 * (1 - q) + 0.35))
                }
            }
        }
        .frame(height: 58)
    }

    private static func point(_ q: Double, _ a: CGPoint, _ c: CGPoint, _ b: CGPoint) -> CGPoint {
        let u = 1 - q
        return CGPoint(x: u * u * a.x + 2 * u * q * c.x + q * q * b.x, y: u * u * a.y + 2 * u * q * c.y + q * q * b.y)
    }
}
