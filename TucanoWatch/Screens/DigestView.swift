import SwiftUI

/// The daily summary: "Resumo do dia", the headline and the lines under it, one button to hear it.
struct DigestView: View {
    let noticeId: String
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.isLuminanceReduced) private var dim
    @State private var state: DigestState = .loading

    private var tint: Color { .tucanoOrange }
    /// The id of the loaded summary, as the server returned it.
    private var replyId: String? {
        if case .loaded(let reply, _, _) = state { return reply.id }
        return nil
    }
    private var reading: Bool { replyId.map { speech.isReading($0) } ?? false }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, reading: true)
            content
            BackButton {
                speech.stop()
                model.screen = .home
            }
        }
        .bottomDock { dock }
        .task { await load() }
    }

    private func load() async {
        state = .loading
        let result = await model.loadDigest(noticeId: noticeId)
        // Cleared on every load, so a cancelled or failed load cannot leave it set for the next summary.
        let autoListen = model.digestAutoListen
        model.digestAutoListen = false
        guard !Task.isCancelled else { return }
        state = result
        if autoListen, case .loaded = state { listen() }
    }

    private func listen() {
        guard case .loaded(let reply, _, _) = state, model.canSpeak else { return }
        model.readAloud(reply, settings: settings, speech: speech)
    }

    /// Hide the listen button when the server has no voice, the way the reply screen does.
    private var canListen: Bool {
        if case .loaded = state { return model.canSpeak }
        return false
    }

    // MARK: States

    @ViewBuilder private var content: some View {
        switch state {
        case .loading:
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                ProgressView()
                Text("Buscando o resumo")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        case .empty:
            message("Dia calmo.", hint: nil)
        case .offline:
            message(ReadFailure.offline.message, hint: nil)
        case .loaded(_, let headline, let lines):
            loaded(headline: headline, lines: lines)
        }
    }

    private func message(_ text: String, hint: String?) -> some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            Text(text)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
            if let hint {
                Text(hint)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            if case .offline = state {
                ActionButton(title: "Tentar de novo", fill: .tucanoOrange) { Task { await load() } }
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
    }

    private func loaded(headline: String, lines: [String]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("RESUMO DO DIA")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(NightInk.text(dim, tint))
                Text(headline)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .nightPrivate()
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: settings.bigText ? 15 : 13, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                        .nightPrivate()
                }
                if model.waitingCount > 0 { waitingRow }
                Color.clear.frame(height: 56)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ScreenEdges.side)
            .padding(.top, 38)
        }
    }

    private var waitingRow: some View {
        Button {
            Haptics.click()
            model.screen = .queue
        } label: {
            HStack(spacing: 6) {
                Circle().fill(dim ? NightInk.moon.opacity(0.44) : Color.tucanoOrange).frame(width: 6, height: 6)
                Text("\(model.waitingCount) \(model.waitingCount == 1 ? "precisa" : "precisam") de você")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
            .tucanoGlass()
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    // MARK: Bottom dock

    @ViewBuilder private var dock: some View {
        if canListen {
            ActionButton(title: listenTitle, fill: .tucanoOrange, ember: true) {
                if reading { speech.stop() } else { listen() }
            }
            .handGestureShortcut(.primaryAction)
        }
    }

    private var listenTitle: String { reading ? "Parar" : "Ouvir o resumo" }
}
