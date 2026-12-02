import Foundation
import UserNotifications

/// What we read out of a push, as plain Sendable values.
struct PushInfo: Sendable {
    var category: String
    var title: String
    var body: String
    var approvalId: String?
    var kind: String?
    var messageId: String?
    var agentId: String?
    var skillId: String?
    var replyId: String?
    var actionId: String?
    var text: String?

    init(content: UNNotificationContent, actionId: String? = nil, text: String? = nil) {
        let info = content.userInfo
        category = content.categoryIdentifier
        title = content.title
        body = content.body
        approvalId = info[PushKey.approvalId] as? String
        kind = info[PushKey.kind] as? String
        messageId = info[PushKey.messageId] as? String
        agentId = info[PushKey.agentId] as? String
        skillId = info[PushKey.skillId] as? String
        replyId = info[PushKey.replyId] as? String
        self.actionId = actionId
        self.text = text
    }
}

extension AppModel {
    /// A push arrived while the app is open. Returns how the system should present it.
    func willPresent(_ info: PushInfo) async -> UNNotificationPresentationOptions {
        if info.category == "DONE" {
            Haptics.notification()
            if screen == .home {
                screen = .done(DonePayload(agentId: info.agentId, body: info.body, replyId: info.replyId))
            } else {
                let name = agent(info.agentId)?.name ?? "O agente"
                showNotice("\(name) terminou")
            }
            await refresh()
            return []
        }
        await refresh()
        return [.banner, .sound]
    }

    /// The person tapped the notification or one of its buttons.
    func handleNotificationResponse(_ info: PushInfo) async {
        switch info.actionId {
        case "approve", "refuse":
            guard let id = info.approvalId, let api else { return }
            let isPlainApproval = info.kind == nil || info.kind == ApprovalKind.normal.rawValue
            if info.actionId == "approve", !isPlainApproval {
                // Risky, pasted and account approvals are only decided by holding on the watch.
                Haptics.failure()
                await refresh()
                if approval(id) != nil { screen = .approval(id) }
                return
            }
            do {
                try await api.decide(id: id, DecideRequest(decision: info.actionId == "approve" ? "approved" : "refused", held: nil))
                settle("a:" + id)
            } catch {
                if isResolvedElsewhere(error) { settle("a:" + id) }
                Haptics.failure()
            }
            await refresh()
        case "answer":
            guard let id = info.messageId, let text = info.text, !text.isEmpty, let api else { return }
            do {
                try await api.answer(id: id, text: text)
                settle("q:" + id)
            } catch {
                if isResolvedElsewhere(error) { settle("q:" + id) }
                Haptics.failure()
            }
            await refresh()
        case "skill-approve":
            await refresh()
            guard let id = info.skillId, skill(id) != nil else { showNotice("Já resolvido"); return }
            // Nothing is approved from the banner itself: the 3 s window opens first.
            screen = .confirm(VoiceConfirm(word: "Aprovar", action: .approveSkill(id)))
        case "read-all", "listen":
            await refresh()
            guard let id = info.replyId else {
                screen = .done(DonePayload(agentId: info.agentId, body: info.body, replyId: nil))
                return
            }
            let payload = ReplyPayload(id: id, agentId: info.agentId, preview: info.body)
            screen = info.actionId == "listen" ? .readAloud(payload) : .reply(payload)
        default:
            await refresh()
            switch info.category {
            case "SKILL":
                if let id = info.skillId, skill(id) != nil { screen = .skill(id) }
            case "DONE":
                screen = .done(DonePayload(agentId: info.agentId, body: info.body, replyId: info.replyId))
            case "ASK":
                if let id = info.messageId, question(id) != nil { screen = .question(id) }
            default:
                if let id = info.approvalId, approval(id) != nil { screen = .approval(id) }
            }
        }
    }
}
