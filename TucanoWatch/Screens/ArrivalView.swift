import SwiftUI

/// An answer has arrived. Three states, one main action each:
/// - highlight: who answered, what the person asked, the first sentence big, "Ouvir" and "Responder";
/// - speaking: the answer is read through headphones, the words light up with the voice (see ArrivalParts);
/// - your turn: after the clip, a 6 s window to answer, double tap and talk (see ArrivalParts).
/// Without `askId` and `asked` it is the plain "terminou" screen, like before.
struct ArrivalView: View {
    let payload: ArrivalPayload
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim
    @State private var loader = ReplyLoader()

    enum Stage { case highlight, speaking, yourTurn }

    private var agent: WatchAgent? { model.agent(payload.agentId) }
    private var tint: Color { agent?.tint ?? .tucanoOrange }
    private var name: String { agent?.name ?? "O agente" }

    /// The reply to open in full. Nil when the push did not say which message it was.
    private var replyPayload: ReplyPayload? {
        payload.replyId.map { ReplyPayload(id: $0, agentId: payload.agentId, preview: payload.body) }
    }

    /// The first sentence: the loaded reply's, until then the one the push or the inbox carried.
    private var lead: String {
        (loader.reply?.lead ?? payload.body).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var concernsSpeech: Bool { payload.replyId.map(speech.concerns) ?? false }

    private var stage: Stage {
        #if DEBUG
        switch DebugLaunch.screenName {
        case "speaking": return .speaking
        case "followup": return .yourTurn
        default: break
        }
        #endif
        if concernsSpeech, speech.isActive { return .speaking }
        if concernsSpeech, speech.phase == .finished, settings.followUp { return .yourTurn }
        return .highlight
    }

    private var speechFailure: SpeechPlayer.Failure? {
        guard concernsSpeech, case .failed(let failure) = speech.phase else { return nil }
        return failure
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            switch stage {
            case .highlight: highlight
            case .speaking:
                ArrivalSpeaking(payload: payload, agent: agent, tint: tint, lead: lead, onRespond: respond)
            case .yourTurn:
                ArrivalYourTurn(
                    name: name, tint: tint, onRespond: respond,
                    onHearAll: hearAll,
                    onDone: leave)
            }
            BackButton { leave() }
        }
        .task { await begin() }
        .task(id: stage) { await yourTurnWindow() }
        .onChange(of: speech.phase) { _, new in
            // The summary was heard to the end: it counts as read.
            if new == .finished, let id = payload.replyId, speech.concerns(id) { model.markReplyRead(id) }
        }
        .onChange(of: stage) { _, new in
            if new == .yourTurn { Haptics.click() }
        }
        .onChange(of: speech.hasHeadphones) { _, connected in
            // An automatic start that could not play is tried again when the headphones connect.
            guard connected, payload.speak == .auto, !speech.isActive, let id = payload.replyId, !speech.hasAutoRead(id) else { return }
            Task { await startSpeech(auto: true) }
        }
    }

    // MARK: Flow

    private func begin() async {
        guard payload.replyId != nil else { return }
        // The summary clip needs no reply text, so it starts at once; the whole-reply path waits for it.
        if settings.briefFirst { await startSpeechIfAsked() }
        await loader.load(id: payload.replyId ?? "", api: model.api)
        guard !Task.isCancelled else { return }
        if !settings.briefFirst { await startSpeechIfAsked() }
    }

    private func startSpeechIfAsked() async {
        switch payload.speak {
        case .none: break
        case .auto: await startSpeech(auto: true)
        case .asked: await startSpeech(auto: false)
        }
    }

    private func startSpeech(auto: Bool) async {
        if !settings.briefFirst, loader.reply == nil, let id = payload.replyId {
            await loader.load(id: id, api: model.api)
        }
        guard !Task.isCancelled else { return }
        model.speakArrival(payload, auto: auto, reply: loader.reply, settings: settings, speech: speech)
    }

    /// The 6 s of "Quer responder?": when the ring ends, back to where the person was.
    private func yourTurnWindow() async {
        guard stage == .yourTurn else { return }
        #if DEBUG
        if DebugLaunch.screenName == "followup" { return }
        #endif
        try? await Task.sleep(for: .seconds(6))
        if !Task.isCancelled { leave() }
    }

    /// "Ouvir inteira": the whole reply, read aloud on its own screen.
    private var hearAll: (() -> Void)? {
        guard let reply = replyPayload else { return nil }
        return { model.openReadAloud(reply) }
    }

    private func leave() {
        speech.stop()
        model.advance()
    }

    /// Starts listening as a command to this agent, in the same thread as the answer.
    private func respond() {
        model.startListening(.command(agentId: payload.agentId, replyTo: payload.replyId))
    }

    // MARK: Highlight

    private var highlight: some View {
        ScrollView {
            VStack(spacing: 6) {
                header
                if let asked = payload.asked, !asked.isEmpty {
                    Text("Você pediu: \(asked)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                leadText
                status
                if let failure = speechFailure {
                    Text(failure.message)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, Color.tucanoOrange))
                        .multilineTextAlignment(.center)
                }
                // Down here, past the dock: the way into the whole reply and the way out.
                if let replyPayload, model.canSpeak {
                    ActionButton(title: "Ler tudo", height: 36) { model.openReply(replyPayload) }
                        .padding(.top, 4)
                }
                Button {
                    Haptics.click()
                    leave()
                } label: {
                    Text("Agora não")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Room for the dock, so the last line never sits under the buttons.
                Color.clear.frame(height: 52)
            }
            .padding(.horizontal, 8)
            .padding(.top, ScreenEdges.belowClock)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .bottomDock { highlightDock }
    }

    private var header: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dim ? NightInk.moon : Color.tucanoOrange)
                .frame(width: 6, height: 6)
            AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 18)
            Text("\(name) \(payload.asked == nil ? "terminou" : "respondeu")")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(NightInk.text(dim, Color.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        // Clears the back button and the clock on both sides.
        .padding(.horizontal, 36)
    }

    /// The first sentence, big and bold. While the reply loads there is a spinner; if it fails, why.
    @ViewBuilder private var leadText: some View {
        if !lead.isEmpty {
            Text(lead)
                .font(.system(size: settings.bigText ? 20 : 18, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(7)
                .nightPrivate()
        } else if payload.replyId == nil {
            Text("Terminou o que você pediu.")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
        } else if case .failed(let failure) = loader.state {
            Text(failure.message)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
        } else {
            ProgressView().padding(.vertical, 8)
        }
    }

    /// "+4 tópicos · 2 min de leitura", once the reply is loaded.
    @ViewBuilder private var status: some View {
        if let reply = loader.reply {
            let topics = reply.extraTopics
            Text(topics > 0
                ? "+\(topics) \(topics == 1 ? "tópico" : "tópicos") · \(reply.minutes) min de leitura"
                : "\(reply.minutes) min de leitura")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var highlightDock: some View {
        HStack(spacing: 6) {
            if let replyPayload {
                if model.canSpeak {
                    ActionButton(title: "Ouvir", fill: .tucanoOrange, ember: true) { Task { await startSpeech(auto: false) } }
                        .handGestureShortcut(.primaryAction)
                } else {
                    ActionButton(title: "Ler tudo", fill: .tucanoOrange, ember: true) { model.openReply(replyPayload) }
                        .handGestureShortcut(.primaryAction)
                }
                ActionButton(title: "Responder", action: respond)
            } else {
                ActionButton(title: "Pronto", action: leave)
                ActionButton(title: "Responder", fill: .tucanoOrange, ember: true, action: respond)
                    .handGestureShortcut(.primaryAction)
            }
        }
    }
}
