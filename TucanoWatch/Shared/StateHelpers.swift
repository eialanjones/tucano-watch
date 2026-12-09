import Foundation

extension PendingItem {
    var title: String {
        switch self {
        case .approval(let a): a.title
        case .question(let q): q.question
        case .skill(let s): s.title
        case .unknown: ""
        }
    }

    var isRisk: Bool {
        if case .approval(let a) = self, a.kind == .risk { return true }
        return false
    }
}

extension WatchState {
    /// Risk first, then the server order (newest first).
    var sortedPending: [PendingItem] {
        let known = pending.filter { if case .unknown = $0 { false } else { true } }
        return known.filter(\.isRisk) + known.filter { !$0.isRisk }
    }

    /// Distinct agents that are waiting on the person, in queue order.
    var waitingAgents: [WatchAgent] {
        var seen = Set<String>()
        return sortedPending.compactMap { item in
            guard let id = item.agentId, seen.insert(id).inserted else { return nil }
            return agent(id)
        }
    }

    var workingAgents: [WatchAgent] { agents.filter(\.working) }
    var tuca: WatchAgent? { agents.first { $0.handle == "tuca" } }

    func agent(_ id: String?) -> WatchAgent? {
        guard let id else { return nil }
        return agents.first { $0.id == id }
    }
}

/// "Rafa e Léo trabalhando" — nil when nobody is working.
func workingLine(_ agents: [WatchAgent]) -> String? {
    let names = agents.map(\.name)
    switch names.count {
    case 0: return nil
    case 1: return "\(names[0]) trabalhando"
    case 2: return "\(names[0]) e \(names[1]) trabalhando"
    case 3: return "\(names[0]), \(names[1]) e \(names[2]) trabalhando"
    default: return "\(names[0]), \(names[1]) e mais \(names.count - 2) trabalhando"
    }
}
