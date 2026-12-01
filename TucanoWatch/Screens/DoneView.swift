import SwiftUI

struct DoneView: View {
    let payload: DonePayload
    @Environment(AppModel.self) private var model

    private var agent: WatchAgent? { model.agent(payload.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint, tint2: .aurora2(agent))
            ScrollView {
                VStack(spacing: 6) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 72)
                    Text("\(agent?.name ?? "O agente") terminou")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(tint)
                    if !payload.body.isEmpty {
                        Text(payload.body)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .lineLimit(5)
                    }
                    HStack(spacing: 6) {
                        Button {
                            model.startListening(.command(agentId: payload.agentId))
                        } label: {
                            Label("Responder", systemImage: "mic.fill")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .tucanoGlass()
                        }
                        .buttonStyle(.plain)
                        Button {
                            Haptics.click()
                            model.advance()
                        } label: {
                            Text("Fechar")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .tucanoGlass()
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
            }
        }
    }
}

struct DecidedView: View {
    let info: DecidedInfo
    @Environment(AppModel.self) private var model

    private var detail: String {
        let what: String
        switch info.state {
        case "approved": what = "aprovado"
        case "refused": what = "recusado"
        case "answered": what = "respondido"
        default: what = "resolvido"
        }
        if let by = info.by, !by.isEmpty { return "Já foi \(what) por \(by)." }
        return "Já foi \(what) em outro lugar."
    }

    var body: some View {
        ZStack {
            TintedBackground(tint: .tucanoOrange, tint2: Color(red: 0.3, green: 0.2, blue: 0.1))
            VStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Color.tucanoOrange)
                Text("Já decidido")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text(detail)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    Haptics.click()
                    model.advance()
                } label: {
                    Text("Ok")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .tucanoGlass()
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
        }
    }
}
