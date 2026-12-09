import Foundation

/// Last known state, shared between the app, the notification scenes and the widgets via the App Group.
struct WatchSnapshot: Codable, Sendable {
    let state: WatchState
    let savedAt: Date
}

/// What the widgets need about the attention queue: how many things wait, and the top few.
struct AttentionSnapshot: Codable, Sendable {
    let total: Int
    let top: [WatchNeed]
}

enum SharedStore {
    static let groupID = "group.io.mentorfy.tucano.watch"
    private static let key = "snapshot.v1"
    private static let attentionKey = "attention.v1"
    static let attentionTopLimit = 5

    static func save(_ state: WatchState) {
        guard let defaults = UserDefaults(suiteName: groupID),
              let data = try? JSONEncoder().encode(WatchSnapshot(state: withoutCommands(state), savedAt: .now)) else { return }
        defaults.set(data, forKey: key)
    }

    static func load() -> WatchSnapshot? {
        guard let data = UserDefaults(suiteName: groupID)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WatchSnapshot.self, from: data)
    }

    /// The widgets only show the count and each title, so the reasons and details are not kept in the group.
    static func saveAttention(total: Int, top: [WatchNeed]) {
        let titles = top.prefix(attentionTopLimit).map { need -> WatchNeed in
            var copy = need
            copy.why = nil
            copy.detail = nil
            return copy
        }
        guard let defaults = UserDefaults(suiteName: groupID),
              let data = try? JSONEncoder().encode(AttentionSnapshot(total: total, top: titles)) else { return }
        defaults.set(data, forKey: attentionKey)
    }

    static func loadAttention() -> AttentionSnapshot? {
        guard let data = UserDefaults(suiteName: groupID)?.data(forKey: attentionKey) else { return nil }
        return try? JSONDecoder().decode(AttentionSnapshot.self, from: data)
    }

    static func clear() {
        UserDefaults(suiteName: groupID)?.removeObject(forKey: key)
        UserDefaults(suiteName: groupID)?.removeObject(forKey: attentionKey)
    }

    /// Widgets never show the command text, so it is not kept in the shared copy.
    private static func withoutCommands(_ state: WatchState) -> WatchState {
        let pending = state.pending.map { item -> PendingItem in
            guard case .approval(let a) = item else { return item }
            return .approval(PendingApproval(
                id: a.id, agentId: a.agentId, kind: a.kind, title: a.title, why: a.why,
                command: nil, conversation: a.conversation, at: a.at
            ))
        }
        return WatchState(me: state.me, agents: state.agents, pending: pending, replies: state.replies)
    }
}
