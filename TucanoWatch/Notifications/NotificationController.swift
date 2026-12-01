import SwiftUI
import UserNotifications
import WatchKit

struct NotificationContent {
    var title = ""
    var body = ""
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

/// One controller serves APPROVE, OPEN, ASK and DONE; the system adds the category buttons.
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
        content = NotificationContent(title: c.title, body: c.body, agent: state?.agent(agentId))
    }
}
