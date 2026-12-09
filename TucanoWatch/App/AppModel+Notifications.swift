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
    /// Attention fields. An older server omits them: nil.
    var type: String?
    var level: String?
    var why: String?
    var noticeId: String?
    var taskId: String?
    var conversationId: String?
    /// The system delivers it without sound or banner (interruption level passive).
    var passive: Bool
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
        type = info[PushKey.type] as? String
        level = info[PushKey.level] as? String
        why = info[PushKey.why] as? String
        noticeId = info[PushKey.noticeId] as? String
        taskId = info[PushKey.taskId] as? String
        conversationId = info[PushKey.conversationId] as? String
        passive = content.interruptionLevel == .passive
        askId = info[PushKey.askId] as? String
        asked = (info[PushKey.asked] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
        self.actionId = actionId
        self.text = text
    }
}

extension AppModel {
    /// A push arrived while the app is open. Returns how the system should present it.
    func willPresent(_ info: PushInfo) async -> UNNotificationPresentationOptions {
        // Quiet: the list only. No haptic, no navigation; the state just catches up. A type this build does not
        // know is quiet too.
        if info.level == "quiet" || info.level == "off" || info.passive || NoticeType(wire: info.type) == .unknown {
            await refresh()
            return [.list]
        }
        // Call: the wrist signature of its group replaces the system sound.
        let hasLevel = info.level != nil
        // (An answer has its own arrival haptic, below.)
        if hasLevel, info.category != "DONE", let group = NoticeType(wire: info.type).hapticGroup { await Haptics.signature(group) }
        if info.category == "DONE" {
            // An answer opens now, or waits for Home when the person is busy; it has its own haptic.
            arrive(info.arrival, forced: false)
            await refresh()
            return [.banner]
        }
        await refresh()
        return hasLevel ? [.banner] : [.banner, .sound]
    }

    /// Opens the screen of a delivery, task, raised hand, failure, goal or digest notice (and the digest
    /// buttons: `info.actionId` is "digest-view", "digest-listen" or "digest-adjust").
    func openNotice(_ info: PushInfo) {
        switch info.actionId {
        case "digest-adjust":
            screen = .notices
            return
        case "digest-view", "digest-listen":
            guard let noticeId = info.noticeId else { screen = .queue; return }
            if info.actionId == "digest-listen" { digestAutoListen = true }
            screen = .digest(noticeId)
            return
        default:
            break
        }
        screen = route(for: info)
    }

    /// The person tapped the notification or one of its buttons.
    func handleNotificationResponse(_ info: PushInfo) async {
        switch info.actionId {
        case "approve", "refuse":
            guard let id = info.approvalId, let api else { return }
            let isPlainApproval = (info.kind == nil || info.kind == ApprovalKind.normal.rawValue)
                && info.type != NoticeType.approvalRisk.rawValue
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
        case "later":
            return
        case Push.muteActionId:
            await muteAgent(info)
        case "task-dismiss":
            guard let id = info.taskId, let api else { screen = .queue; return }
            do {
                try await api.decideTask(id: id, TaskDecision(decision: "dismiss"))
                Haptics.success()
            } catch {
                if !isResolvedElsewhere(error) { Haptics.failure() }
            }
            await refresh()
        case "hand-reply":
            guard let text = info.text, !text.isEmpty, let api else { screen = .queue; return }
            do {
                _ = try await api.say(SayRequest(text: text, agentId: info.agentId))
                Haptics.success()
            } catch {
                Haptics.failure()
            }
            await refresh()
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
            case "DELIVERY", "TASK", "HAND", "FAIL", "GOAL", "DIGEST":
                openNotice(info)
            default:
                if let id = info.approvalId, approval(id) != nil { screen = .approval(id) }
            }
        }
    }
}
