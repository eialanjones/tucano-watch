import SwiftUI

/// "Ouvir as novas": the start of each new reply read through headphones, oldest first, one after the other.
/// Each clip marks its reply as read when it ends or is skipped. At the end: all caught up.
struct BriefingView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim
    /// The replies to hear, fixed when the briefing starts (reading them does not shorten it).
    @State private var queue: [WatchReplyItem] = []
    @State private var ready = false

    private var current: WatchReplyItem? { speech.briefCurrent }
    private var agent: WatchAgent? { model.agent(current?.agentId) }
    private var tint: Color { agent?.tint ?? .tucanoOrange }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, reading: true)
            content
            BackButton { leave() }
        }
        .task { await begin() }
    }

    private func leave() {
        speech.stop()
        model.homePage = .replies
        model.screen = .home
    }

    private func begin() async {
        guard model.canSpeak, let api = model.api else { return }
        if !model.replies.loaded { await model.replies.loadFirst(api: api) }
        guard !Task.isCancelled else { return }
        queue = model.replies.unreadOldestFirst
        ready = true
        guard !queue.isEmpty, model.screen == .briefing else { return }
        speech.startBrief(queue, api: api, speed: settings.speed, own: settings.ownVoices) { id in
            model.markReplyRead(id)
        }
    }

    // MARK: States

    @ViewBuilder private var content: some View {
        if !model.canSpeak {
            problem("A voz ainda não foi ligada.", hint: "Peça a quem cuida do Tucano.", retry: nil)
        } else if ready && queue.isEmpty {
            ending
        } else if speech.briefItems != nil {
            switch speech.phase {
            case .finished: ending
            case .failed(let failure):
                problem(failure.message, retryTitle: failure == .noHeadphones ? "Já conectei" : "Tentar de novo", retry: { speech.retryCurrent() })
            default:
                if let item = current { playing(item) } else { preparing }
            }
        } else {
            preparing
        }
    }

    private var preparing: some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoOrange, state: .working, size: 56)
            Text("Preparando as novas")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
            ProgressView()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func problem(_ message: String, hint: String? = nil, retryTitle: String = "Tentar de novo", retry: (() -> Void)?) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            AvatarView(definition: agent?.avatar ?? model.tuca?.avatar, color: tint, state: .idle, size: 48)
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
        let count = queue.count
        // The words in the middle, the two ways out pinned to the bottom like every other screen.
        return VStack(spacing: 6) {
            Spacer(minLength: 0)
            AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoGreen, state: .done, mood: .happy, size: 52)
            Text("Tudo em dia")
                .font(.system(size: 17, weight: .bold, design: .rounded))
            Text(count == 0
                 ? "Não tem nada novo para ouvir."
                 : (count == 1 ? "Você ouviu a nova.\nEla fica na caixa como lida." : "Você ouviu as \(count) novas.\nElas ficam na caixa como lidas."))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true) // two full lines, never "novas...."
            Spacer(minLength: 0)
            // Room for the dock, so the text never sits under the buttons.
            Color.clear.frame(height: 50)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .bottomDock {
            HStack(spacing: 6) {
                ActionButton(title: "Ok", fill: .tucanoOrange) { Haptics.success(); leave() }
                    .handGestureShortcut(.primaryAction)
                ActionButton(title: "Responder") { model.startListening(.command(agentId: nil)) }
            }
        }
    }

    // MARK: Playing

    private func playing(_ item: WatchReplyItem) -> some View {
        // Scrolls, so every control stays reachable on 41/42 mm watches with big text.
        ScrollView {
            VStack(spacing: 4) {
                ZStack {
                    Ripples(tint: dim ? NightInk.moon : tint, active: speech.phase == .playing)
                    AvatarView(definition: agent?.avatar, color: tint, state: speech.phase == .playing ? .working : .idle, size: 38)
                }
                .frame(width: 70, height: 52)
                (Text("\(speech.partIndex + 1) de \(speech.partCount) · \(agent?.name ?? "Agente")")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    + Text(" · \(item.timeText)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                spoken(item)
                segments
                controls
                HStack(spacing: 6) {
                    ActionButton(title: "Ouvir inteira", height: 32) {
                        speech.stop()
                        model.markReplyRead(item.id)
                        model.openReadAloud(ReplyPayload(id: item.id, agentId: item.agentId, preview: item.lead))
                    }
                    ActionButton(title: "Ler", height: 32) {
                        speech.stop()
                        model.openReply(item)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 10)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    /// The start of the reply as a page of words: spoken ones bright, the one being said in the agent's color.
    /// The clip opens with "<Agent>.", so the highlight counts that name first to keep time with the audio.
    private func spoken(_ item: WatchReplyItem) -> some View {
        let words = "\(agent?.name ?? "Agente"). \(item.lead)".split(whereSeparator: \.isWhitespace).map(String.init)
        let page = settings.bigText ? 8 : 13
        return TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let fraction = speech.duration > 0 ? min(1, speech.currentTime / speech.duration) : 0
            let lit = max(0, min(words.count - 1, Int(Double(words.count) * fraction)))
            Text(window(words, lit: lit, page: page))
                .font(.system(size: settings.bigText ? 16 : 13, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .frame(maxWidth: .infinity, minHeight: 56)
                .nightPrivate()
                .animation(.easeOut(duration: 0.2), value: lit / page)
        }
    }

    private func window(_ words: [String], lit: Int, page: Int) -> AttributedString {
        guard !words.isEmpty else { return AttributedString("…") }
        // A fixed page of words: only the color moves while it is said, and the page turns when it is done.
        let from = (lit / page) * page
        let to = min(words.count, from + page)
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

    /// One bar per reply: heard ones bright, the one playing in the agent's color.
    @ViewBuilder private var segments: some View {
        let count = speech.partCount
        if count > 1 {
            if count <= 16 {
                HStack(spacing: 3) {
                    ForEach(0..<count, id: \.self) { i in
                        Capsule()
                            .fill(dim ? NightInk.moon.opacity(i == speech.partIndex ? 0.8 : (i < speech.partIndex ? 0.5 : 0.17)) : (i == speech.partIndex ? tint : Color.white.opacity(i < speech.partIndex ? 0.7 : 0.18)))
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
            IconButton(symbol: "backward.end.fill", label: "Voltar", size: 40) { speech.previous() }
            IconButton(
                symbol: speech.phase == .playing ? "pause.fill" : "play.fill",
                label: speech.phase == .playing ? "Pausar" : "Continuar",
                size: 48,
                busy: speech.phase == .loading
            ) { speech.toggle() }
            .handGestureShortcut(.primaryAction)
            IconButton(symbol: "forward.end.fill", label: "Pular para a próxima", size: 40) { speech.next() }
        }
    }
}
