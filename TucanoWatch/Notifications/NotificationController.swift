import SwiftUI
import UserNotifications
import WatchKit

struct NotificationContent {
    var title = ""
    var body = ""
    /// What the person asked, when this answers a request sent from the watch.
    var asked: String?
    var agent: WatchAgent?
}

struct NotificationView: View {
    let content: NotificationContent

    var body: some View {
        let tint = content.agent?.tint ?? .tucanoOrange
        HStack(alignment: .top, spacing: 8) {
            AvatarView(definition: content.agent?.avatar, color: tint, state: .waiting, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                if let asked = content.asked {
                    Text("Você pediu: \(asked)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if !content.body.isEmpty {
                    Text(content.body)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// One controller serves APPROVE, OPEN, ASK, DONE and SKILL; the system adds the category buttons.
final class NotificationController: WKUserNotificationHostingController<NotificationView> {
    private var content = NotificationContent()

    override var body: NotificationView { NotificationView(content: content) }

    override func didReceive(_ notification: UNNotification) {
        let c = notification.request.content
        let info = c.userInfo
        let state = SharedStore.load()?.state
        var agentId = info[PushKey.agentId] as? String
        if agentId == nil, let id = info[PushKey.approvalId] as? String ?? info[PushKey.messageId] as? String {
            agentId = state?.pending.first { $0.id == "a:" + id || $0.id == "q:" + id }?.agentId
        }
        // A skill: the agent comes from the saved queue; without it the push text alone is shown.
        if agentId == nil, let id = info[PushKey.skillId] as? String {
            agentId = state?.pending.first { $0.id == "s:" + id }?.agentId
        }
        let asked = (info[PushKey.asked] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
        content = NotificationContent(title: c.title, body: c.body, asked: asked, agent: state?.agent(agentId))
    }
}
