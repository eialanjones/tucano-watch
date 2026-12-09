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
    /// On a DONE push that answers a request sent from the watch: its id and its text.
    var askId: String?
    var asked: String?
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
        askId = info[PushKey.askId] as? String
        asked = (info[PushKey.asked] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
        self.actionId = actionId
        self.text = text
    }
}

extension AppModel {
    /// A push arrived while the app is open. Returns how the system should present it.
    func willPresent(_ info: PushInfo) async -> UNNotificationPresentationOptions {
        if info.category == "DONE" {
            // Opens now, or waits for Home when the person is busy; either way it has its own haptic.
            arrive(info.arrival, forced: false)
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
        case "listen":
            // The person asked to hear it: the answer opens and is read, with a failure shown if there are no headphones.
            await refresh()
            var payload = info.arrival
            // Only an answer with a reply id can be read; without one it simply opens.
            if payload.replyId != nil { payload.speak = .asked }
            arrive(payload, forced: true)
        case "respond":
            await refresh()
            if let id = info.replyId { markShown(id) }
            startListening(.command(agentId: info.agentId, replyTo: info.replyId))
        case "read-all":
            await refresh()
            guard let id = info.replyId else {
                arrive(info.arrival, forced: true)
                return
            }
            screen = .reply(ReplyPayload(id: id, agentId: info.agentId, preview: info.body))
        default:
            await refresh()
            switch info.category {
            case "SKILL":
                if let id = info.skillId, skill(id) != nil { screen = .skill(id) }
            case "DONE":
                arrive(info.arrival, forced: true)
            case "ASK":
                if let id = info.messageId, question(id) != nil { screen = .question(id) }
            default:
                if let id = info.approvalId, approval(id) != nil { screen = .approval(id) }
            }
        }
    }
}
