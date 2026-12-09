import Foundation
import WidgetKit

// Everything that needs the person, ranked by the server (`state.needs`). An older server sends none:
// `state.needs` is nil and the app keeps working from `pending`.

extension NoticeType {
    /// Types that call the person on their own: after a decision the app opens the next one. The quiet types
    /// (task suggestions, goal alerts, the digest) wait in the queue instead.
    var callsPerson: Bool {
        switch self {
        case .approvalRisk, .approval, .question, .reviewForMe, .deliveryForMe, .raisedHand, .failed, .accountLimit: true
        default: false
        }
    }
}

extension WatchNeed {
    /// Types the person can dismiss with "Ok, visto": there is nothing to decide, only to know.
    var canBeSeen: Bool {
        switch type {
        case .raisedHand, .failed, .goalAlert, .accountLimit: true
        default: false
        }
    }

    /// The key `AppModel.settle` uses, so a need decided here leaves the list at once. It matches the
    /// pending-item ids ("a:", "q:", "s:") for approvals, questions and skills.
    var settleKey: String {
        switch type {
        case .approvalRisk, .approval: "a:" + ref
        case .question: "q:" + ref
        case .reviewForMe: "s:" + ref
        default: "n:" + id
        }
    }

    /// The short label above the title in the queue.
    var kindLabel: String {
        switch type {
        case .approvalRisk: "Alto risco"
        case .approval: "Aprovação"
        case .question: "Pergunta"
        case .reviewForMe: "Para aprovar"
        case .deliveryForMe: "Entrega"
        case .taskSuggested: "Tarefa sugerida"
        case .raisedHand: "Chamou você"
        case .failed: "Deu errado"
        case .accountLimit: "Conta no limite"
        case .goalAlert: "Meta"
        default: "Aviso"
        }
    }

    var isRiskNeed: Bool { type == .approvalRisk || risk == true }
}

extension AppModel {
    /// What waits on the person: the server's list (minus what was marked as seen), or nothing when the server is older.
    var needs: [WatchNeed] {
        (state?.needs ?? []).filter { need in
            need.type != .unknown && !(need.canBeSeen && seenNeedIDs.contains(need.id))
        }
    }

    /// How many things wait on the person. The old pending count when the server sends no needs list.
    var waitingCount: Int { state?.needs != nil ? needs.count : pending.count }

    func need(_ id: String) -> WatchNeed? { needs.first { $0.id == id } }

    /// The screen for one need. Approvals, questions and skills use the screens that already exist.
    func screen(for need: WatchNeed) -> Screen {
        switch need.type {
        case .approvalRisk, .approval: approval(need.ref) != nil ? .approval(need.ref) : .queue
        case .question: question(need.ref) != nil ? .question(need.ref) : .queue
        case .reviewForMe: skill(need.ref) != nil ? .skill(need.ref) : .queue
        case .deliveryForMe: .delivery(need.id)
        case .taskSuggested: .task(need.id)
        case .raisedHand: .raisedHand(need.id)
        case .failed, .accountLimit: .failure(need.id)
        case .goalAlert: .goal(need.id)
        case .digest: .digest(need.noticeId ?? need.ref)
        default: .queue
        }
    }

    /// After a decision: the next need when it calls the person, the queue when only quiet things remain,
    /// or Home when nothing waits.
    func advanceAttention() {
        guard let first = needs.first else {
            screen = .home
            return
        }
        screen = first.type.callsPerson ? screen(for: first) : .queue
    }

    /// Whether the watch can open a need's screen. A skill the watch does not hold can only be reviewed on the computer.
    func canOpen(_ need: WatchNeed) -> Bool {
        switch need.type {
        case .reviewForMe: skill(need.ref) != nil
        default: true
        }
    }

    /// "Ok, visto": hides the need on this watch until the server stops listing it, then moves on.
    func markSeen(_ id: String) {
        seenNeedIDs.insert(id)
        UserDefaults.standard.set(Array(seenNeedIDs), forKey: "attention.seenNeeds")
        writeAttentionSnapshot()
        WidgetCenter.shared.reloadAllTimelines()
        Haptics.click()
        advanceAttention()
    }

    /// After each refresh: forget seen marks the server no longer lists, and leave a screen whose need is gone.
    func refreshAttention() {
        guard let list = state?.needs else { return }
        let ids = Set(list.map(\.id))
        if !seenNeedIDs.isSubset(of: ids) {
            seenNeedIDs.formIntersection(ids)
            UserDefaults.standard.set(Array(seenNeedIDs), forKey: "attention.seenNeeds")
        }
        switch screen {
        case .delivery(let id), .task(let id), .raisedHand(let id), .failure(let id), .goal(let id):
            if need(id) == nil { advanceAttention() }
        default: break
        }
    }

    /// The copy of the list the widgets read.
    func writeAttentionSnapshot() {
        if state?.needs != nil {
            SharedStore.saveAttention(total: needs.count, top: needs)
        } else {
            SharedStore.saveAttention(total: pending.count, top: [])
        }
    }

    // MARK: Decisions

    func decideDelivery(_ need: WatchNeed, accepted: Bool, note: String?) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.decideDelivery(id: need.ref, DeliveryDecision(decision: accepted ? "accepted" : "adjust", note: note))
            Haptics.success()
            settle(need.settleKey)
            screen = .success(accepted ? "Entrega aceita" : "Devolvido")
            Task { await refresh() }
        } catch {
            if isResolvedElsewhere(error) { settle(need.settleKey) }
            handle(error, fallback: .delivery(need.id))
        }
    }

    func decideSuggestedTask(_ need: WatchNeed, accept: Bool) async {
        guard let api, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await api.decideTask(id: need.ref, TaskDecision(decision: accept ? "accept" : "dismiss"))
            Haptics.success()
            settle(need.settleKey)
            screen = .success(accept ? "Tarefa aceita" : "Deixei de lado")
            Task { await refresh() }
        } catch {
            if isResolvedElsewhere(error) { settle(need.settleKey) }
            handle(error, fallback: .task(need.id))
        }
    }

    // MARK: Push routing

    /// The screen a delivery, task, raised-hand, failure or goal notification opens. The queue when its need is
    /// not in the list (already resolved, or not told apart from others).
    func route(for info: PushInfo) -> Screen {
        var type = NoticeType(wire: info.type)
        if type == .unknown {
            switch info.category {
            case "DELIVERY": type = .deliveryForMe
            case "TASK": type = .taskSuggested
            case "HAND": type = .raisedHand
            case "FAIL": type = .failed
            case "GOAL": type = .goalAlert
            default: return .queue
            }
        }
        let sameKind: [NoticeType] = (type == .failed || type == .accountLimit) ? [.failed, .accountLimit] : [type]
        let candidates = needs.filter { sameKind.contains($0.type) }
        let keys = [info.taskId, info.conversationId, info.noticeId].compactMap { $0 }
        let match = candidates.first { n in
            keys.contains(n.ref) || keys.contains(n.id)
                || (n.noticeId != nil && n.noticeId == info.noticeId)
                || (n.conversationId != nil && n.conversationId == info.conversationId)
        } ?? candidates.first { $0.agentId != nil && $0.agentId == info.agentId }
            ?? (candidates.count == 1 ? candidates.first : nil)
        guard let match else { return .queue }
        return screen(for: match)
    }
}
