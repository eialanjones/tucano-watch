import SwiftUI
import UserNotifications
import WatchKit

struct NotificationContent {
    var title = ""
    var body = ""
    /// What the person asked, when this answers a request sent from the watch.
    var asked: String?
    var agent: WatchAgent?
    /// Plain-language reason this notice was sent; empty when the server did not send one.
    var why = ""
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
                        .foregroundStyle(Color.secondary)
                        .nightPrivate()
                        .privacySensitive()
                }
                if !content.why.isEmpty {
                    Text("Por que recebi isto?")
                        .font(.system(size: 9, weight: .bold, design: .rounded).smallCaps())
                        .foregroundStyle(Color.secondary)
                        .padding(.top, 4)
                    Text(content.why)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Color.secondary)
                        .nightPrivate()
                        .privacySensitive()
                }
            }
            Spacer(minLength: 0)
        }
        .nightInkRoot()
    }
}

/// One controller serves every category (`Push.categoryIds`); the system adds the category buttons.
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
        let agent = state?.agent(agentId)
        let asked = (info[PushKey.asked] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
        let why = (info[PushKey.why] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        content = NotificationContent(title: c.title, body: c.body, asked: asked, agent: agent, why: why)
        // The buttons of the category. "Silenciar <Agente> 1 h" comes with the agent id, named from the cached
        // agent when there is one, and the generic label otherwise.
        let actions = Push.actions(for: c.categoryIdentifier, agentName: agent?.name)
        // Mute needs the agent the push itself names (`muteAgent` reads it from there).
        let pushedAgent = info[PushKey.agentId] as? String != nil
        notificationActions = pushedAgent
            ? actions
            : actions.filter { $0.identifier != Push.muteActionId }
    }
}
