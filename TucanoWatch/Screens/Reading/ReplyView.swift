import SwiftUI

/// The whole reply, formatted for reading on the wrist: the first sentence large, then the rest in blocks,
/// with progress on the right edge. The place where the person stopped is remembered.
struct ReplyView: View {
    let payload: ReplyPayload
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim
    @State private var loader = ReplyLoader()
    @State private var position = ScrollPosition()
    @State private var metrics = ScrollMetrics()

    private var agent: WatchAgent? { model.agent(payload.agentId) }
    private var size: CGFloat { settings.bigText ? 16 : 13 }
    /// Scrolled into the text: the back button hides so it doesn't sit on the words.
    private var reading: Bool { metrics.offset > 24 }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, reading: true)
            switch loader.state {
            case .ready(let reply): reading(reply, tint: tint)
            case .loading: loading(tint: tint)
            case .failed(let failure): failed(failure, tint: tint)
            }
            // Out of the way once the reading starts; back at the top of the text.
            BackButton { model.advance() }
                .opacity(reading ? 0 : 1)
                .allowsHitTesting(!reading)
                .animation(.easeOut(duration: 0.2), value: reading)
        }
        // Only once the reply is here: while loading or on an error there is no dark band at the bottom.
        .overlay(alignment: .bottom) {
            if let reply = loader.reply { Color.clear.bottomDock { dock(reply) } }
        }
        .task { await load() }
    }

    private func load() async {
        await loader.load(id: payload.id, api: model.api)
        guard let reply = loader.reply else { return }
        // The inbox was never loaded (deep link, push, toast): load it in the background so "next reply" can show.
        if model.replies.items.isEmpty, let api = model.api {
            Task { await model.replies.loadFirst(api: api) }
        }
        // Opened and shown: it counts as read, here and on the server. Already read here: nothing to send.
        if model.replies.items.first(where: { $0.id == reply.id })?.unread != false {
            model.markReplyRead(reply.id)
        }
        // Back to where the person stopped, once the text is laid out.
        let saved = ReplyCache.offset(reply.id)
        if saved > 0 {
            try? await Task.sleep(for: .milliseconds(150))
            position.scrollTo(y: saved)
        }
        guard !Task.isCancelled, model.screen.keepsReading else { return }
        model.autoRead(reply, settings: settings, speech: speech)
    }

    // MARK: States

    private func reading(_ reply: WatchReply, tint: Color) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 26)
                    Text(meta(reply))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.leading, 44) // beside the back button, not under it
                Text(Inline.styled(reply.lead, dim: dim))
                    .font(.system(size: size + 4, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .nightPrivate()
                BlockList(blocks: rest(of: reply), size: size)
                    .nightPrivate()
                NextReplyCard(replyId: reply.id)
                Color.clear.frame(height: 78)
            }
            .padding(.horizontal, 8)
            .padding(.top, 34)
        }
        // The orange progress bar replaces the system indicator, so only one bar shows on the right.
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .onScrollGeometryChange(for: ScrollMetrics.self) { ScrollMetrics($0) } action: { _, new in
            metrics = new
            ReplyCache.remember(offset: new.offset, for: reply.id)
        }
        .overlay(alignment: .trailing) { ReadingProgress(value: metrics.progress) }
    }

    private func loading(tint: Color) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            ProgressView()
            Text("Abrindo a resposta")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            if !payload.preview.isEmpty {
                Text(payload.preview)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .opacity(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
    }

    private func failed(_ failure: ReadFailure, tint: Color) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            AvatarView(definition: agent?.avatar, color: tint, state: .idle, size: 48)
            Text(failure.message)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
            if failure != .gone {
                ActionButton(title: "Tentar de novo", fill: .tucanoOrange) {
                    Task { await load() }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
    }

    private func dock(_ reply: WatchReply) -> some View {
        HStack(spacing: 6) {
            if model.canSpeak {
                ActionButton(title: "Ouvir", fill: .tucanoOrange) { model.openReadAloud(payload) }
            }
            ActionButton(title: "Responder", fill: model.canSpeak ? nil : .tucanoOrange) {
                model.startListening(.command(agentId: reply.agentId ?? payload.agentId))
            }
        }
    }

    // MARK: Text

    private func meta(_ reply: WatchReply) -> String {
        let time = ReplyClock.hhmm(Date(timeIntervalSince1970: reply.at / 1000))
        return "\(agent?.name ?? "Agente") · \(time) · \(reply.minutes) min"
    }

    /// The blocks after the lead: the first paragraph keeps only what follows its first sentence.
    /// The lead comes as plain text and the paragraph keeps its Markdown, so the cut is found by comparing
    /// both without marks, at a sentence end of the paragraph.
    private func rest(of reply: WatchReply) -> [WatchBlock] {
        var blocks = reply.blocks
        guard let first = blocks.first, first.kind == .p, let cut = leadEnd(in: first.text, lead: reply.lead) else { return blocks }
        let remainder = String(first.text[cut...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if remainder.isEmpty {
            blocks.removeFirst()
        } else {
            blocks[0] = WatchBlock(kind: .p, text: remainder, lines: nil)
        }
        return blocks
    }

    /// Where the lead's sentence ends inside the Markdown paragraph, or nil when the paragraph doesn't start with it.
    private func leadEnd(in markdown: String, lead: String) -> String.Index? {
        let target = Self.bare(lead)
        guard !target.isEmpty else { return nil }
        var i = markdown.startIndex
        while i < markdown.endIndex {
            let next = markdown.index(after: i)
            if ".!?".contains(markdown[i]), next == markdown.endIndex || markdown[next].isWhitespace {
                let head = Self.bare(String(markdown[..<next]))
                if head == target { return next }
                if head.count > target.count { return nil }
            }
            i = next
        }
        return Self.bare(markdown) == target ? markdown.endIndex : nil
    }

    /// Text without Markdown marks or spaces, for comparing what is said rather than how it is written.
    private static func bare(_ text: String) -> String {
        let unlinked = text.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        return String(unlinked.filter { !"*_`~".contains($0) && !$0.isWhitespace })
    }
}
