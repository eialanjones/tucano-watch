import Foundation

/// Decodes one pending item, or nil when its type or shape is unknown to this app build.
private struct LossyPendingItem: Decodable {
    let item: PendingItem?

    init(from decoder: Decoder) throws {
        item = try? PendingItem(from: decoder)
    }
}

private struct LossyNeed: Decodable {
    let need: WatchNeed?
    init(from decoder: Decoder) throws { need = try? WatchNeed(from: decoder) }
}

/// Decodes one ask, or nil when its shape is unknown to this app build.
private struct LossyAsk: Decodable {
    let ask: WatchAsk?

    init(from decoder: Decoder) throws {
        ask = try? WatchAsk(from: decoder)
    }
}

/// A newer server may send item types this app does not know yet: skip those instead of failing the whole state.
extension WatchState {
    private enum Keys: String, CodingKey { case me, agents, pending, replies, needs, asks }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        me = try c.decode(Me.self, forKey: .me)
        agents = try c.decode([WatchAgent].self, forKey: .agents)
        var list = try c.nestedUnkeyedContainer(forKey: .pending)
        var items: [PendingItem] = []
        while !list.isAtEnd {
            if let item = try list.decode(LossyPendingItem.self).item { items.append(item) }
        }
        pending = items
        // A malformed or missing summary never fails the whole state.
        replies = (try? c.decodeIfPresent(WatchRepliesSummary.self, forKey: .replies)) ?? .empty
        // Needs decode one by one: a malformed need is dropped, never the whole list or the state.
        needs = try? c.decodeIfPresent([LossyNeed].self, forKey: .needs)?.compactMap(\.need)
        asks = (try? c.decodeIfPresent([LossyAsk].self, forKey: .asks))?.compactMap(\.ask)
    }
}
