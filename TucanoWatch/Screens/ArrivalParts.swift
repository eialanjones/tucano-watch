import SwiftUI

/// The answer being read through the headphones: the agent, the Tuca talking, the echo of what was asked and the
/// words lighting up with the voice. One main action: "Pausar".
struct ArrivalSpeaking: View {
    let payload: ArrivalPayload
    let agent: WatchAgent?
    let tint: Color
    let lead: String
    let onRespond: () -> Void
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                who
                ZStack {
                    Ripples(tint: dim ? NightInk.moon : tint, active: speech.phase == .playing)
                    Tuca(mode: speech.phase == .playing ? .speaking : .idle, halo: .clear)
                        .frame(width: 58, height: 58)
                }
                .frame(width: 84, height: 62)
                if payload.hasEcho, let asked = payload.asked, speech.arrivalClip != nil {
                    Text("Sobre \(asked)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                spoken
                Color.clear.frame(height: 52)
            }
            .padding(.horizontal, 8)
            .padding(.top, ScreenEdges.belowClock)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .bottomDock {
            HStack(spacing: 6) {
                ActionButton(title: speech.phase == .paused ? "Continuar" : "Pausar", fill: .tucanoOrange, ember: true,
                             busy: speech.phase == .loading) { speech.toggle() }
                    .handGestureShortcut(.primaryAction)
                ActionButton(title: "Responder", action: onRespond)
            }
        }
    }

    /// "Junior" and a chip saying the voice is in the headphones.
    private var who: some View {
        HStack(spacing: 5) {
            AvatarView(definition: agent?.avatar, color: tint, state: speech.phase == .playing ? .working : .idle, size: 18)
            Text(agent?.name ?? "O agente")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 3) {
                Image(systemName: "headphones").font(.system(size: 9, weight: .bold))
                Text("no fone").font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 6)
            .frame(height: 18)
            .tucanoGlass()
        }
        .padding(.horizontal, 36)
    }

    // MARK: Words

    /// What is being said: the first sentence for the summary clip, the current part for a whole reply.
    private var text: String {
        if speech.arrivalClip != nil { return lead }
        if let reply = speech.reply, reply.parts.indices.contains(speech.partIndex) { return reply.parts[speech.partIndex] }
        return lead
    }

    /// Words the clip says before the first sentence: the echo of the request.
    private var echoWords: Int {
        guard payload.hasEcho, speech.arrivalClip?.withAsk == true, let asked = payload.asked else { return 0 }
        return asked.split(whereSeparator: \.isWhitespace).count + 1
    }

    /// The words as a page: said ones bright, the one being said in the agent's color. The linear fraction of the
    /// clip is the same one the briefing uses.
    private var spoken: some View {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let page = settings.bigText ? 8 : 13
        return TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let fraction = progress(at: context.date)
            let heard = Int(Double(words.count + echoWords) * fraction) - echoWords
            let lit = max(0, min(words.count - 1, heard))
            Text(window(words, lit: lit, page: page, started: heard >= 0))
                .font(.system(size: settings.bigText ? 16 : 14, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(5)
                .frame(maxWidth: .infinity, minHeight: 56)
                .nightPrivate()
                .animation(.easeOut(duration: 0.2), value: lit / page)
        }
    }

    private func progress(at date: Date) -> Double {
        #if DEBUG
        if DebugLaunch.screenName == "speaking", speech.duration == 0 {
            return (date.timeIntervalSinceReferenceDate / 8).truncatingRemainder(dividingBy: 1)
        }
        #endif
        return speech.duration > 0 ? min(1, speech.currentTime / speech.duration) : 0
    }

    private func window(_ words: [String], lit: Int, page: Int, started: Bool) -> AttributedString {
        guard !words.isEmpty else { return AttributedString("…") }
        // A fixed page of words: only the color moves while it is said, and the page turns when it is done.
        let from = (lit / page) * page
        let to = min(words.count, from + page)
        var out = AttributedString(from > 0 ? "… " : "")
        for i in from..<to {
            var word = AttributedString(words[i] + " ")
            if dim {
                word.foregroundColor = NightInk.moon.opacity(i > lit || !started ? 0.4 : 0.8)
            } else {
                word.foregroundColor = !started || i > lit ? Color.white.opacity(0.4) : (i < lit ? Color.white : tint)
            }
            out += word
        }
        if to < words.count { out += AttributedString("…") }
        return out
    }
}

/// "Quer responder?": after the clip, a 6 s ring around a happy Tuca. Double tap (or tap) and talk; the answer goes
/// in the same thread. When the ring ends the screen closes by itself (the parent does that).
struct ArrivalYourTurn: View {
    let name: String
    let tint: Color
    let onRespond: () -> Void
    let onHearAll: (() -> Void)?
    let onDone: () -> Void
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ScrollView {
            VStack(spacing: 5) {
                Button(action: onRespond) {
                    ZStack {
                        CountdownRing(tint: dim ? NightInk.moon.opacity(0.8) : Color.white.opacity(0.9), lineWidth: 4, duration: 6)
                        Tuca(mode: .delivered, halo: .clear)
                            .frame(width: 62, height: 62)
                    }
                    .frame(width: 84, height: 84)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Responder")
                Text("Quer responder?")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                Text("Toque duplo e fale.\nSegue com \(name).")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Color.clear.frame(height: 52)
            }
            .padding(.horizontal, 8)
            .padding(.top, ScreenEdges.belowClock)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .bottomDock {
            HStack(spacing: 6) {
                if let onHearAll { ActionButton(title: "Ouvir inteira", action: onHearAll) }
                ActionButton(title: "Pronto", action: onDone)
            }
        }
    }
}
