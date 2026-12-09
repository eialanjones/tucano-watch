import Foundation

/// What the person asked from this watch and has not heard back yet. The server is the source of truth
/// (`state.asks`); the watch only adds the request it just sent until the server lists it.
extension AppModel {
    /// A request listed by the server this recently is still shown before the server lists it (a slow refresh).
    private static let localGrace: Double = 20_000
    /// A request that takes longer than this gets the "ainda está nisso" notice, when the person turned it on.
    private static let slowAfter: Double = 2 * 60 * 1000

    /// A request still "working" after this long is no longer shown as current (the server never finished it).
    private static let staleAfter: Double = 30 * 60 * 1000

    /// The newest request that is still being worked on.
    var currentAsk: WatchAsk? {
        asks.filter { $0.state == .working && Self.nowMs - $0.at < Self.staleAfter }.max { $0.at < $1.at }
    }

    /// The request that was just sent: shown at once, before the next refresh brings the server's list.
    func trackAsk(id: String, agentId: String?, text: String) {
        guard !asks.contains(where: { $0.id == id }) else { return }
        asks.append(WatchAsk(id: id, agentId: agentId ?? tuca?.id, text: text, at: Self.nowMs, state: .working))
    }

    /// Reconciles with the list a refresh brought. `nil` means an older server that does not know requests:
    /// nothing is kept, so the app behaves as it did before.
    func syncAsks(_ server: [WatchAsk]?) {
        guard let server else {
            if !asks.isEmpty { asks = [] }
            return
        }
        let wasWorking = Set(asks.filter { $0.state == .working }.map(\.id))
        let listed = Set(server.map(\.id))
        let now = Self.nowMs
        let justSent = asks.filter { !listed.contains($0.id) && $0.state == .working && now - $0.at < Self.localGrace }
        let merged = server + justSent
        // A request this watch knew as working that the server now reports as stopped: said once, as it changes.
        let stopped = server.first { $0.state == .stopped && wasWorking.contains($0.id) }
        if merged != asks { asks = merged }
        if let stopped {
            Haptics.failure()
            showNotice("\(agent(stopped.agentId)?.name ?? "O agente") não conseguiu")
        }
        slowNoticed.formIntersection(Set(asks.filter { $0.state == .working }.map(\.id)))
        noticeSlowAsk()
        surfaceFinishedAsk(wasWorking: wasWorking)
        flushArrival()
    }

    // MARK: Slow requests

    /// One tap and one notice per request that is still going after two minutes (only when turned on in Ajustes).
    private func noticeSlowAsk() {
        guard AppSettings.shared.slowNotice, let ask = currentAsk, !slowNoticed.contains(ask.id),
              Self.nowMs - ask.at > Self.slowAfter else { return }
        // Never over a screen where the person is talking, writing or confirming: the next refresh tries again.
        switch screen {
        case .listen, .compose, .confirm, .route, .connect, .offline: return
        default: break
        }
        slowNoticed.insert(ask.id)
        Haptics.notification()
        showNotice("\(agent(ask.agentId)?.name ?? "O agente") ainda está nisso")
    }

    // MARK: Finished requests

    /// The newest finished request whose answer was not shown yet becomes an arrival. Older ones are marked as shown:
    /// they stay in the replies inbox, but never queue up one screen after another.
    private func surfaceFinishedAsk(wasWorking: Set<String>) {
        let finished = asks
            .filter { $0.state == .done && $0.replyId != nil }
            .sorted { $0.at < $1.at }
        var candidates: [WatchAsk] = []
        for ask in finished {
            guard let replyId = ask.replyId, !hasShown(replyId) else { continue }
            // Read already (on the phone, or opened from the inbox): nothing to announce.
            if isKnownRead(replyId) {
                markShown(replyId)
                continue
            }
            guard wasWorking.contains(ask.id) || answeredRecently(ask) else {
                markShown(replyId)
                continue
            }
            candidates.append(ask)
        }
        guard let newest = candidates.last else { return }
        for older in candidates.dropLast() { if let id = older.replyId { markShown(id) } }
        arrive(arrivalPayload(for: newest), forced: false)
    }

    /// The replies inbox has this reply and the person already read it.
    func isKnownRead(_ replyId: String) -> Bool {
        guard let item = replies.items.first(where: { $0.id == replyId }) else { return false }
        return !item.unread
    }

    /// The answer came in less than 10 minutes ago. The reply's own time is used when the inbox knows it;
    /// otherwise the time of the request (a request that took long and is not known here counts as old).
    private func answeredRecently(_ ask: WatchAsk) -> Bool {
        guard let replyId = ask.replyId else { return false }
        let answeredAt: Double
        if let item = replies.items.first(where: { $0.id == replyId }) {
            answeredAt = item.at
        } else if let latest = state?.replies.latest, latest.id == replyId {
            answeredAt = latest.at
        } else {
            answeredAt = ask.at
        }
        return Self.nowMs - answeredAt < 10 * 60 * 1000
    }

    private func arrivalPayload(for ask: WatchAsk) -> ArrivalPayload {
        let replyId = ask.replyId
        let lead = replies.items.first { $0.id == replyId }?.lead
            ?? (state?.replies.latest?.id == replyId ? state?.replies.latest?.lead : nil)
        // Longer asks are cut with "…", the way the server cuts them, so they get no echo (see ArrivalPayload.hasEcho).
        let asked = ask.text.count > 80 ? String(ask.text.prefix(79)) + "…" : ask.text
        return ArrivalPayload(
            agentId: ask.agentId, replyId: replyId, askId: ask.id,
            asked: ask.text.isEmpty ? nil : asked, body: lead ?? "")
    }

    private static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}
