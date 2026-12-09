import Foundation

extension AppModel {
    // MARK: Decide & answer

    func decide(_ approval: PendingApproval, approved: Bool, held: Bool = false) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.decide(id: approval.id, DecideRequest(decision: approved ? "approved" : "refused", held: held ? true : nil))
            Haptics.success()
            settle("a:" + approval.id)
            screen = .success(approved ? "Aprovado" : "Recusado")
            Task { await refresh() }
        } catch {
            if isResolvedElsewhere(error) { settle("a:" + approval.id) }
            handle(error, fallback: .approval(approval.id))
        }
    }

    func answer(_ question: PendingQuestion, text: String) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.answer(id: question.id, text: text)
            Haptics.success()
            settle("q:" + question.id)
            screen = .success("Resposta enviada")
            Task { await refresh() }
        } catch {
            if isResolvedElsewhere(error) { settle("q:" + question.id) }
            handle(error, fallback: .question(question.id))
        }
    }

    /// The item is no longer waiting: someone else decided or answered it, or the server says it is gone.
    func isResolvedElsewhere(_ error: Error) -> Bool {
        switch error as? APIError {
        case .gone, .decided, .answered: true
        default: false
        }
    }

    // MARK: Voice

    /// Turns a recording into the next screen. Nothing is decided here: voice always passes the 3 s window.
    /// `silent` means the person spoke too little to be heard, so there is no recording at all.
    func processVoice(_ audio: Data?, intent: ListenIntent, micDenied: Bool, silent: Bool) async {
        let back = origin(of: intent)
        guard let audio else {
            Haptics.failure()
            if micDenied {
                showNotice("Libere o microfone nos Ajustes do relógio")
            } else if silent {
                showNotice("Não entendi, fale de novo")
            } else {
                showNotice("Não consegui gravar. Tente de novo.")
            }
            screen = back
            return
        }
        guard audio.count > 16_000, let api else {
            showNotice("Não entendi, fale de novo")
            Haptics.failure()
            screen = back
            return
        }
        let heard: HearResponse
        do {
            var voiceTarget: String?
            if case .command = intent { voiceTarget = AppSettings.shared.voiceTarget }
            heard = try await api.hear(wav: audio, target: voiceTarget)
        } catch {
            handle(error, fallback: back)
            return
        }
        let text = heard.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            showNotice("Não entendi, fale de novo")
            Haptics.failure()
            screen = back
            return
        }
        Haptics.click()
        switch intent {
        case .command(let preset, let replyTo):
            let target = preset ?? heard.to.agentId
            let body = preset != nil ? text : (heard.to.rest.isEmpty ? text : heard.to.rest)
            if heard.to.missing == true {
                showNotice("O agente escolhido não está mais disponível. Foi para o Tuca.")
            }
            screen = .route(RoutePlan(text: body, agentId: target, by: preset == nil ? heard.to.by : nil, via: heard.to.via, replyTo: replyTo))
        case .decide(let id):
            guard let verdict = YesNo.decision(text) else {
                showNotice("Diga “pode” ou “não”")
                Haptics.failure()
                screen = back
                return
            }
            screen = .confirm(VoiceConfirm(word: verdict ? "pode" : "não", action: verdict ? .approve(id) : .refuse(id)))
        case .answer(let id):
            guard let question = question(id) else { advance(); return }
            if let index = YesNo.option(text, count: question.options.count) {
                let label = question.options[index].label
                screen = .confirm(VoiceConfirm(word: "\(index + 1) · \(label)", action: .answer(id: id, text: label)))
            } else {
                screen = .confirm(VoiceConfirm(word: text, action: .answer(id: id, text: text)))
            }
        case .delivery(let needId):
            guard need(needId) != nil else { advance(); return }
            if YesNo.acceptsDelivery(text) {
                screen = .confirm(VoiceConfirm(word: "Aceitar", action: .acceptDelivery(id: needId)))
            } else if YesNo.isBareReturn(text) {
                showNotice("Diga também o que ajustar.")
                Haptics.failure()
                screen = back
            } else {
                screen = .confirm(VoiceConfirm(word: text, action: .sendBack(id: needId, note: text)))
            }
        case .skill(let id):
            guard skill(id) != nil else { advance(); return }
            guard let verdict = YesNo.decision(text) else {
                showNotice("Diga “aprova” ou “não”")
                Haptics.failure()
                screen = back
                return
            }
            screen = .confirm(VoiceConfirm(word: verdict ? "Aprovar" : "Recusar", action: verdict ? .approveSkill(id) : .refuseSkill(id)))
        }
    }

    func cancelConfirm(_ confirm: VoiceConfirm) {
        Haptics.click()
        switch confirm.action {
        case .approve(let id), .refuse(let id): screen = .approval(id)
        case .answer(let id, _): screen = .question(id)
        case .approveSkill(let id), .refuseSkill(let id): screen = .skill(id)
        case .acceptDelivery(let id), .sendBack(let id, _): screen = .delivery(id)
        case .acceptTask(let id), .dismissTask(let id): screen = .task(id)
        }
    }

    func runConfirm(_ confirm: VoiceConfirm) async {
        switch confirm.action {
        case .approve(let id):
            if let a = approval(id) { await decide(a, approved: true) } else { advance() }
        case .refuse(let id):
            if let a = approval(id) { await decide(a, approved: false) } else { advance() }
        case .answer(let id, let text):
            if let q = question(id) { await answer(q, text: text) } else { advance() }
        case .approveSkill(let id):
            if let k = skill(id) { await decideSkill(k, approve: true) } else { advance() }
        case .refuseSkill(let id):
            if let k = skill(id) { await decideSkill(k, approve: false) } else { advance() }
        case .acceptDelivery(let id):
            if let n = need(id) { await decideDelivery(n, accepted: true, note: nil) } else { advance() }
        case .sendBack(let id, let note):
            if let n = need(id) { await decideDelivery(n, accepted: false, note: note) } else { advance() }
        case .acceptTask(let id):
            if let n = need(id) { await decideSuggestedTask(n, accept: true) } else { advance() }
        case .dismissTask(let id):
            if let n = need(id) { await decideSuggestedTask(n, accept: false) } else { advance() }
        }
    }

    // MARK: Say

    func say(_ text: String, agentId: String?, replyTo: String? = nil) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let sent = try await api.say(SayRequest(text: text, agentId: agentId, replyTo: replyTo))
            Haptics.success()
            trackAsk(id: sent.messageId, agentId: agentId, text: text)
            beginHold()
            lastDelivery = Delivery(agentId: agentId, at: Date())
            screen = .sent(agentId: agentId, asked: text)
            Task { await refresh() }
        } catch {
            handle(error, fallback: .compose(draft: text, agentId: agentId, replyTo: replyTo))
        }
    }
}
