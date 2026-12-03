import SwiftUI

/// The reply being read aloud through headphones: the agent with ripples, the words being said lit up, the
/// parts of the reply and big controls. At the end it asks whether to answer.
struct ReadAloudView: View {
    let payload: ReplyPayload
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim
    @State private var loader = ReplyLoader()

    private var agent: WatchAgent? { model.agent(payload.agentId) }
    private var tint: Color { agent?.tint ?? .tucanoOrange }
    /// The player is reading this very reply (not another one, not nothing).
    private var mine: Bool { speech.reply?.id == payload.id }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, reading: true)
            content
            BackButton {
                speech.stop()
                model.screen = .reply(payload)
            }
        }
        .task { await begin() }
    }

    private func begin() async {
        guard model.canSpeak else { return }
        // Reading by itself already started on the previous screen: just show it.
        if speech.isReading(payload.id) { return }
        await loader.load(id: payload.id, api: model.api)
        guard !Task.isCancelled, model.screen.keepsReading else { return }
        guard let reply = loader.reply else { return }
        model.readAloud(reply, settings: settings, speech: speech)
    }

    private func restart() {
        loader = ReplyLoader()
        Task { await begin() }
    }

    // MARK: States

    @ViewBuilder private var content: some View {
        if !model.canSpeak {
            problem("A voz ainda não foi ligada.", hint: "Peça a quem cuida do Tucano.", retry: nil)
        } else if case .failed(let failure) = loader.state {
            problem(failure.message, retry: failure != .gone ? { restart() } : nil)
        } else if mine {
            switch speech.phase {
            case .finished: ending
            case .failed(let failure):
                problem(failure.message, retryTitle: failure == .noHeadphones ? "Já conectei" : "Tentar de novo", retry: { speech.retryCurrent() })
            default: if let reply = speech.reply { playing(reply) }
            }
        } else {
            preparing
        }
    }

    private var preparing: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            AvatarView(definition: agent?.avatar, color: tint, state: .working, size: 56)
            Text("Preparando a voz")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
            ProgressView()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func problem(_ message: String, hint: String? = nil, retryTitle: String = "Tentar de novo", retry: (() -> Void)?) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            AvatarView(definition: agent?.avatar, color: tint, state: .idle, size: 48)
            Text(message)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
            if let hint {
                Text(hint)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let retry {
                ActionButton(title: retryTitle, fill: .tucanoOrange, action: retry)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
    }

    private var ending: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 60)
            Text("Quer responder?")
                .font(.system(size: 17, weight: .bold, design: .rounded))
            Text("Toque duplo e fale.\n\(agent?.name ?? "O agente") recebe na conversa.")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            ActionButton(title: "Responder", fill: .tucanoOrange) {
                model.startListening(.command(agentId: payload.agentId))
            }
            .handGestureShortcut(.primaryAction)
            .padding(.top, 4)
            ActionButton(title: "Agora não") { model.advance() }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
    }

    // MARK: Playing

    private func playing(_ reply: WatchReply) -> some View {
        VStack(spacing: 5) {
            Spacer(minLength: 0)
            ZStack {
                Ripples(tint: tint, active: speech.phase == .playing)
                AvatarView(definition: agent?.avatar, color: tint, state: speech.phase == .playing ? .working : .idle, size: 38)
            }
            .frame(width: 70, height: 56)
            Text(route)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            spoken(reply)
            segments
            controls
            Text("Coroa: volume · toque duplo: pausa")
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .frame(maxWidth: .infinity)
    }

    private var route: String {
        let device = speech.routeName ?? "Fones"
        let voice = settings.ownVoices && agent?.voice == true ? "voz de \(agent?.name ?? "")" : "voz padrão"
        return "\(device) · \(voice)"
    }

    /// The part being said, as a window of words: spoken ones bright, the one being said in the agent's color.
    private func spoken(_ reply: WatchReply) -> some View {
        let text = reply.parts.indices.contains(speech.partIndex) ? reply.parts[speech.partIndex] : ""
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let fraction = speech.duration > 0 ? min(1, speech.currentTime / speech.duration) : 0
            let lit = min(words.count - 1, Int(Double(words.count) * fraction))
            Text(window(words, lit: max(0, lit)))
                .font(.system(size: settings.bigText ? 17 : 14, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .frame(maxWidth: .infinity, minHeight: 72)
                .nightPrivate()
                .animation(.easeOut(duration: 0.2), value: lit / (settings.bigText ? 8 : 13))
        }
    }

    private func window(_ words: [String], lit: Int) -> AttributedString {
        guard !words.isEmpty else { return AttributedString("…") }
        // A fixed page of words: only the color moves while it is said, and the page turns when it is done.
        // (A window that slid with each word shifted the whole text every time and could not be read.)
        let size = settings.bigText ? 8 : 13
        let from = (lit / size) * size
        let to = min(words.count, from + size)
        var out = AttributedString(from > 0 ? "… " : "")
        for i in from..<to {
            var word = AttributedString(words[i] + " ")
            if dim {
                word.foregroundColor = NightInk.moon.opacity(i > lit ? 0.4 : 0.8)
            } else {
                word.foregroundColor = i < lit ? Color.white : (i == lit ? tint : Color.white.opacity(0.4))
            }
            out += word
        }
        if to < words.count { out += AttributedString("…") }
        return out
    }

    /// One mark per part of the reply; a single bar when there are too many to draw.
    @ViewBuilder private var segments: some View {
        let count = speech.partCount
        if count > 1 {
            if count <= 16 {
                HStack(spacing: 3) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule()
                            .fill(dim ? NightInk.moon.opacity(i == speech.partIndex ? 0.8 : (i < speech.partIndex ? 0.5 : 0.17)) : (i == speech.partIndex ? tint : tint.opacity(i < speech.partIndex ? 0.6 : 0.2)))
                            .frame(height: 4)
                    }
                }
            } else {
                ProgressView(value: Double(speech.partIndex + 1), total: Double(count)).tint(dim ? NightInk.moon : tint)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            IconButton(symbol: "backward.end.fill", label: "Voltar um trecho", size: 44) { speech.previous() }
            IconButton(
                symbol: speech.phase == .playing ? "pause.fill" : "play.fill",
                label: speech.phase == .playing ? "Pausar" : "Continuar",
                size: 52,
                busy: speech.phase == .loading
            ) { speech.toggle() }
            .handGestureShortcut(.primaryAction)
            IconButton(symbol: "forward.end.fill", label: "Pular um trecho", size: 44) { speech.next() }
        }
    }
}

/// Soft rings that spread out from the agent while it speaks. Still when idle or when motion is reduced.
struct Ripples: View {
    let tint: Color
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        TimelineView(.animation(paused: !active || reduceMotion || dim)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let p = active ? ((t / 2.4) + Double(i) / 3).truncatingRemainder(dividingBy: 1) : 0
                    Circle()
                        .stroke(dim ? NightInk.moon.opacity(active ? 0.5 : 0) : tint.opacity(active ? (1 - p) * 0.45 : 0), lineWidth: dim ? 1 : 2)
                        .scaleEffect(0.6 + p * 0.5)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
