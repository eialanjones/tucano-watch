import Foundation

/// Last known state, shared between the app, the notification scenes and the widgets via the App Group.
struct WatchSnapshot: Codable, Sendable {
    let state: WatchState
    let savedAt: Date
}

enum SharedStore {
    static let groupID = "group.io.mentorfy.tucano.watch"
    private static let key = "snapshot.v1"

    static func save(_ state: WatchState) {
        guard let defaults = UserDefaults(suiteName: groupID),
              let data = try? JSONEncoder().encode(WatchSnapshot(state: withoutCommands(state), savedAt: .now)) else { return }
        defaults.set(data, forKey: key)
    }

    static func load() -> WatchSnapshot? {
        guard let data = UserDefaults(suiteName: groupID)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WatchSnapshot.self, from: data)
    }

    static func clear() {
        UserDefaults(suiteName: groupID)?.removeObject(forKey: key)
    }

    /// Widgets never show the command or request text, so it is not kept in the shared copy.
    private static func withoutCommands(_ state: WatchState) -> WatchState {
        let pending = state.pending.map { item -> PendingItem in
            guard case .approval(let a) = item else { return item }
            return .approval(PendingApproval(
                id: a.id, agentId: a.agentId, kind: a.kind, title: a.title, why: a.why,
                command: nil, conversation: a.conversation, at: a.at
            ))
        }
        // Only the agent and the time of a request are kept, never what was said.
        let asks = state.asks?.map { WatchAsk(id: $0.id, agentId: $0.agentId, text: "", at: $0.at, state: $0.state, replyId: $0.replyId) }
        return WatchState(me: state.me, agents: state.agents, pending: pending, replies: state.replies, asks: asks)
    }
}
