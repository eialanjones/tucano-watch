import SwiftUI

#if DEBUG
/// Development-only launch arguments, so screens can be captured in the simulator (which has no touch input
/// here) using the server's real state. Never compiled into release builds.
///   -noPushPrompt          skip the notification permission prompt
///   -server <url> -key <k> use a test server for this launch only (nothing is saved)
///   -wristDown             draw everything in the wrist-down (Always On, "mata ao luar") look
///   -hour <0-24>           paint the forest at this hour (ForestPalette reads it)
///   -screen <name>         after the first refresh open: home, replies, briefing, today, pace, queue, approval, question, skill, compose,
///                          arrival / speaking / followup (the answer screens: newest finished request, or -replyId <id>
///                          [-agentId <id>] [-body <lead>] [-asked <text>]), sent (the newest request, or -asked <text> [-agentId <id>]),
///                          reply / listen (with -replyId <id> [-agentId <id>] [-body <push text>]),
///                          notices (noticeTypes and quietHours open it too: they are pushed from there),
///                          digest (-noticeId <id> when no digest need is listed), delivery / task / hand / failure / goal
///                          (the first need of that kind in the list)
///   -fakeAttention         DEBUG SAMPLE DATA: a made-up needs list, one per kind, see `sampleNeeds`
///   -prefsState <s>        offline | failed: sets UserDefaults "debug.prefsState" for the notice prefs store to read
///   -haptic <group>        needs | wrong | done | summary: plays that signature once, after the first refresh
enum DebugLaunch {
    private static let args: [String] = {
        let args = ProcessInfo.processInfo.arguments
        // Runs at the first launch-argument read. The flag is cleared when absent so it never sticks between launches.
        if let i = args.firstIndex(of: "-prefsState"), i + 1 < args.count {
            UserDefaults.standard.set(args[i + 1], forKey: "debug.prefsState")
        } else {
            UserDefaults.standard.removeObject(forKey: "debug.prefsState")
        }
        return args
    }()

    static var skipsPushPrompt: Bool { args.contains("-noPushPrompt") }

    static var forcesWristDown: Bool { args.contains("-wristDown") }

    static var screenName: String? { value("-screen") }

    static var fakesAttention: Bool { args.contains("-fakeAttention") }

    static func value(_ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

extension View {
    /// Forces the wrist-down look when launched with `-wristDown`. Apply outside `nightInkRoot()`.
    @ViewBuilder func debugWristDown() -> some View {
        if DebugLaunch.forcesWristDown {
            environment(\.isLuminanceReduced, true)
        } else {
            self
        }
    }
}

extension AppModel {
    /// Opens the requested screen once, from the real pending items.
    func applyDebugScreen() {
        playDebugHaptic()
        guard let name = DebugLaunch.screenName else { return }
        switch name {
        case "notices", "noticeTypes", "quietHours":
            // The sub-settings are pushed from inside the Avisos screen (no Screen case of their own): open it.
            screen = .notices
        case "digest":
            let need = needs.first { $0.type == .digest }
            screen = .digest(need?.noticeId ?? need?.ref ?? DebugLaunch.value("-noticeId") ?? "debug")
        case "delivery", "task", "hand", "failure", "goal":
            let kinds: [NoticeType] = switch name {
            case "delivery": [.deliveryForMe]
            case "task": [.taskSuggested]
            case "hand": [.raisedHand]
            case "failure": [.failed, .accountLimit]
            default: [.goalAlert]
            }
            if let need = needs.first(where: { kinds.contains($0.type) }) { screen = screen(for: need) }
        case "replies": screen = .home; homePage = .replies
        case "briefing": screen = .briefing
        case "today": screen = .home; homePage = .today
        case "pace": screen = .home; homePage = .pace
        case "queue": screen = .queue
        case "skill":
            for item in pending { if case .skill(let k) = item { screen = .skill(k.id); return } }
        case "compose": screen = .compose(draft: "", agentId: nil)
        case "sent":
            // The newest request the server knows, or the one given on the command line.
            let ask = state?.asks?.max { $0.at < $1.at }
            let text = DebugLaunch.value("-asked") ?? ask?.text ?? "Quantos erros tivemos hoje?"
            screen = .sent(agentId: DebugLaunch.value("-agentId") ?? ask?.agentId, asked: text)
        case "arrival", "speaking", "followup":
            // A real finished request from the server, unless -replyId says which reply to show.
            let ask = state?.asks?.filter { $0.state == .done && $0.replyId != nil }.max { $0.at < $1.at }
            guard let id = DebugLaunch.value("-replyId") ?? ask?.replyId ?? state?.replies.latest?.id else { return }
            let lead = DebugLaunch.value("-body") ?? (state?.replies.latest?.id == id ? state?.replies.latest?.lead : nil) ?? ""
            let asked = DebugLaunch.value("-asked") ?? ask?.text
            screen = .arrival(ArrivalPayload(agentId: DebugLaunch.value("-agentId") ?? ask?.agentId, replyId: id,
                                             askId: ask?.id, asked: asked, body: lead))
        case "reply", "listen":
            // -replyId <id> -agentId <id> -body <text>: a real reply from the server, opened as a push would.
            guard let id = DebugLaunch.value("-replyId") else { return }
            let agent = DebugLaunch.value("-agentId"), body = DebugLaunch.value("-body") ?? ""
            let reply = ReplyPayload(id: id, agentId: agent, preview: body)
            screen = name == "reply" ? .reply(reply) : .readAloud(reply)
        case "approval":
            for item in pending { if case .approval(let a) = item { screen = .approval(a.id); return } }
        case "question":
            for item in pending { if case .question(let q) = item { screen = .question(q.id); return } }
        default: screen = .home
        }
    }

    private func playDebugHaptic() {
        let group: HapticGroup
        switch DebugLaunch.value("-haptic") {
        case "needs": group = .needsYou
        case "wrong": group = .wentWrong
        case "done": group = .finished
        case "summary": group = .summary
        default: return
        }
        Task { await Haptics.signature(group) }
    }
}

extension DebugLaunch {
    /// DEBUG SAMPLE DATA, not from any server: one need of every kind, for `-fakeAttention`. Compiled out of release.
    /// `agentId` borrows a real agent so avatars and names resolve.
    static func sampleNeeds(agentId: String?) -> [WatchNeed] {
        let now = Date().timeIntervalSince1970 * 1000
        let rows: [(String, String, String?, String?, Bool)] = [
            ("approval_risk", "Apagar a pasta de clientes", "Apaga arquivos que não voltam.", nil, true),
            ("approval", "Enviar o e-mail de boas-vindas", "Vai para 12 pessoas.", nil, false),
            ("question", "Qual preço eu uso na proposta?", "Sem isso o agente não segue.", nil, false),
            ("review_for_me", "Novo jeito de responder clientes", "Aprender isso muda as próximas respostas.", nil, false),
            ("delivery_for_me", "Proposta pronta para revisar", "Ficou pronta agora há pouco.", "Revisei os 3 pontos que você pediu.", false),
            ("task_suggested", "Organizar as faturas do mês", "Você costuma pedir isso toda sexta.", nil, false),
            ("raised_hand", "Preciso da sua opinião", "O agente parou e quer falar com você.", "Escolher entre duas datas de entrega.", false),
            ("failed", "Não consegui enviar a planilha", "O envio recusou o arquivo.", "O arquivo passou do tamanho aceito.", false),
            ("goal_alert", "Meta de vendas da semana", "Você está atrás do ritmo.", "Faltam 4 vendas até sexta.", false),
            ("account_limit", "Conta perto do limite", "O uso passou de 90%.", nil, false),
            ("digest", "Resumo do dia", nil, nil, false),
        ]
        let decoder = JSONDecoder()
        return rows.enumerated().compactMap { index, row in
            var json: [String: Any] = [
                "id": "debug-\(index)", "type": row.0, "title": row.1, "at": now - Double(index) * 60_000,
                "rank": index, "ref": "debug-ref-\(index)", "risk": row.4,
            ]
            if let agentId { json["agentId"] = agentId }
            if let why = row.2 { json["why"] = why }
            if let detail = row.3 { json["detail"] = detail }
            if row.0 == "digest" { json["noticeId"] = "debug-digest" }
            guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
            return try? decoder.decode(WatchNeed.self, from: data)
        }
    }

    /// With `-fakeAttention`, replaces the state's needs list with the sample one. AppModel.refresh must call this
    /// on each fresh state (DEBUG only) for the flag to have any effect.
    static func injectingSampleNeeds(into state: WatchState) -> WatchState {
        guard fakesAttention else { return state }
        var copy = state
        copy.needs = sampleNeeds(agentId: state.agents.first?.id)
        return copy
    }
}
#else
extension View {
    func debugWristDown() -> some View { self }
}
#endif
