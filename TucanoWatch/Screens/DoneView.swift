import SwiftUI

struct DoneView: View {
    let payload: DonePayload
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @State private var loader = ReplyLoader()
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(payload.agentId) }

    /// The reply to open in full. Nil when the push did not say which message it was.
    private var replyPayload: ReplyPayload? {
        payload.replyId.map { ReplyPayload(id: $0, agentId: payload.agentId, preview: payload.body) }
    }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 6) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 64)
                    Text("\(agent?.name ?? "O agente") terminou")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                    if !payload.body.isEmpty {
                        Text(payload.body)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .lineLimit(4)
                            .nightPrivate()
                    }
                    status
                    actions.padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
            }
        }
        .task {
            guard let replyPayload else { return }
            await loader.load(id: replyPayload.id, api: model.api)
            guard !Task.isCancelled, model.screen.keepsReading else { return }
            if let reply = loader.reply { model.autoRead(reply, settings: settings, speech: speech) }
        }
    }

    /// "+4 tópicos · 2 min de leitura", or a tap target while the reply is being read aloud.
    @ViewBuilder private var status: some View {
        if let replyPayload, speech.isReading(replyPayload.id) {
            Button { model.openReadAloud(replyPayload) } label: {
                Text("Lendo em voz alta · toque para ver")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .tucanoGlass()
            }
            .buttonStyle(.plain)
        } else if let reply = loader.reply {
            let topics = reply.extraTopics
            Text(topics > 0
                ? "+\(topics) \(topics == 1 ? "tópico" : "tópicos") · \(reply.minutes) min de leitura"
                : "\(reply.minutes) min de leitura")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 6) {
            if let replyPayload {
                ActionButton(title: "Ler tudo", fill: .tucanoOrange) { model.openReply(replyPayload) }
            }
            HStack(spacing: 6) {
                if let replyPayload, model.canSpeak {
                    ActionButton(title: "Ouvir") { model.openReadAloud(replyPayload) }
                }
                ActionButton(title: "Responder", fill: replyPayload == nil ? .tucanoOrange : nil) {
                    model.startListening(.command(agentId: payload.agentId))
                }
            }
            Button {
                Haptics.click()
                model.advance()
            } label: {
                Text("Agora não")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct DecidedView: View {
    let info: DecidedInfo
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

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
            ForestBackground(scene: ForestScene(light: dim ? nil : .tucanoOrange))
            VStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(dim ? NightInk.moon.opacity(0.9) : Color.tucanoOrange)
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
