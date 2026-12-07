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
            model.screen = .compose(draft: plan.text, agentId: plan.agentId)
        }
        .task {
            Haptics.start()
            try? await Task.sleep(for: .seconds(cancelWindow))
            if !Task.isCancelled { await model.say(plan.text, agentId: plan.agentId) }
        }
    }
}

struct SentView: View {
    let agentId: String?
    @Environment(AppModel.self) private var model

    private var agent: WatchAgent? { model.agent(agentId) ?? model.tuca }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint)
            VStack(spacing: 6) {
                AvatarView(definition: agent?.avatar, color: tint, state: .working, size: 70)
                Text("\(agent?.name ?? "O agente") pegou")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text("Está trabalhando. Aviso aqui quando terminar.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8)
        }
        .task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { model.screen = .home }
        }
    }
}
