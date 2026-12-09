import Foundation

/// The one door an answer comes through: a notification while the app is open, a tap on the notification, a refresh
/// that sees a request finish, or the app coming back with an answer that is still fresh. Each reply is presented once.
extension AppModel {
    private static let shownLimit = 60

    // MARK: Entry

    /// Presents an answer, or keeps it for when the person is back on Home. `forced` is a tap on the notification:
    /// the person asked to see it, so it may replace a screen where they were only reading.
    func arrive(_ payload: ArrivalPayload, forced: Bool) {
        let wasShown = payload.replyId.map(hasShown) ?? false
        if wasShown && !forced { return }
        // The same answer is already on screen.
        if case .arrival(let current) = screen, current.replyId != nil, current.replyId == payload.replyId {
            // A forced "Ouvir" for the answer already on screen still reads it aloud.
            if forced, payload.speak == .asked {
                speakArrival(payload, auto: false, reply: nil, settings: AppSettings.shared, speech: SpeechPlayer.shared)
            }
            return
        }
        guard canPresent(forced: forced) else {
            deferArrival(payload)
            return
        }
        present(payload, auto: !wasShown)
    }

    /// Back on Home: an answer that waited for the person opens now.
    func flushArrival() {
        guard let payload = deferredArrival, screen == .home else { return }
        if let id = payload.replyId, hasShown(id) || isKnownRead(id) {
            markShown(id)
            deferredArrival = nil
            return
        }
        guard canPresent(forced: false) else { return }
        // Only an answer that waited a little while is read aloud; an older one is just highlighted.
        let fresh = Date().timeIntervalSince(payload.receivedAt) < 60
        var due = payload
        if !fresh { due.speak = .none }
        present(due, auto: fresh)
    }

    // MARK: Rules

    /// Listening, writing, confirming (the 3 s window), risk and approvals are never interrupted.
    /// Anything else other than Home only gives way to a tap on the notification.
    private func canPresent(forced: Bool) -> Bool {
        if voice != nil { return false }
        switch screen {
        // .sent is the 2.5 s "pode baixar o pulso" screen: nothing the person is doing, and with the wrist down
        // the answer must not wait for it to return to Home.
        case .home, .sent: return true
        case .listen, .compose, .confirm, .route, .approval, .question, .skill, .skillBody, .queue, .connect, .offline, .decided:
            return false
        default: return forced
        }
    }

    /// The short notice, once per answer; the answer itself opens on Home.
    private func deferArrival(_ payload: ArrivalPayload) {
        var kept = payload
        // The same answer arriving again keeps the time it was first received.
        if let earlier = deferredArrival, let id = payload.replyId, earlier.replyId == id {
            kept.receivedAt = earlier.receivedAt
        }
        deferredArrival = kept
        let key = payload.replyId ?? payload.agentId ?? "-"
        guard announcedArrivals.insert(key).inserted else { return }
        if case .listen = screen {} else { Haptics.arrival() }
        let name = agent(payload.agentId)?.name ?? "O agente"
        showNotice("\(name) \(payload.asked == nil ? "terminou" : "respondeu")")
    }

    private func present(_ payload: ArrivalPayload, auto: Bool) {
        var shown = payload
        let settings = AppSettings.shared
        let speech = SpeechPlayer.shared
        speech.refreshRoute()
        // By itself only for an answer to something the person asked, with headphones already on.
        if shown.speak == .none, auto, settings.voiceOn, canSpeak, shown.askId != nil, shown.replyId != nil, speech.hasHeadphones {
            shown.speak = .auto
        }
        if let id = shown.replyId { markShown(id) }
        deferredArrival = nil
        Haptics.arrival()
        screen = .arrival(shown)
    }

    // MARK: Shown replies

    func hasShown(_ replyId: String) -> Bool { shownReplies.contains(replyId) }

    func markShown(_ replyId: String) {
        shownReplies.removeAll { $0 == replyId }
        shownReplies.append(replyId)
        if shownReplies.count > Self.shownLimit { shownReplies.removeFirst(shownReplies.count - Self.shownLimit) }
        UserDefaults.standard.set(shownReplies, forKey: shownRepliesDefaultsKey)
    }

    // MARK: Speaking

    /// Starts saying the answer: the short summary with an echo of the request, or the whole reply when the person
    /// turned the summary off. `auto` means nobody asked, so it only goes on with headphones already connected.
    /// `reply` is the loaded reply (needed only for the whole-reply path).
    func speakArrival(_ payload: ArrivalPayload, auto: Bool, reply: WatchReply?, settings: AppSettings, speech: SpeechPlayer) {
        guard screen.keepsReading, canSpeak, let api, let id = payload.replyId else { return }
        if auto, !settings.voiceOn || speech.hasAutoRead(id) { return }
        // Without the loaded reply (a tap on "Ouvir" for the answer already on screen) the summary is what can play now.
        if settings.briefFirst || (reply == nil && !auto) {
            speech.startArrival(replyId: id, agentId: payload.agentId, withAsk: payload.hasEcho, api: api,
                                speed: settings.speed, own: settings.ownVoices, auto: auto)
        } else if let reply {
            speech.start(reply, agentId: payload.agentId, api: api, speed: settings.speed, own: settings.ownVoices, auto: auto)
        }
    }
}

extension PushInfo {
    /// The answer a DONE push carries.
    var arrival: ArrivalPayload {
        ArrivalPayload(agentId: agentId, replyId: replyId, askId: askId, asked: asked, body: body)
    }
}
