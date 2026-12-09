import UserNotifications
import WatchKit

/// Notification categories, registration and the background refresh schedule.
enum Push {
    static let refreshInterval: TimeInterval = 15 * 60

    /// Action id of the per-notification mute button.
    static let muteActionId = "mute-agent"

    /// Categories that never get the mute button: a risk decision and the daily summary are not an agent's chatter.
    private static let noMuteCategories: Set<String> = ["RISK", "DIGEST"]

    /// Every notification category the app registers.
    static let categoryIds = ["APPROVE", "RISK", "OPEN", "ASK", "DELIVERY", "TASK", "HAND", "FAIL", "GOAL", "DONE", "DIGEST", "SKILL"]

    /// The buttons of a category (at most 4). `agentName` makes the mute button read "Silenciar <Agente> 1 h";
    /// without it the static "Silenciar 1 h" is used. Used for the registered categories and, with the agent,
    /// for the notification being shown, so both agree.
    static func actions(for category: String, agentName: String? = nil) -> [UNNotificationAction] {
        var list: [UNNotificationAction]
        switch category {
        case "APPROVE":
            list = [
                UNNotificationAction(identifier: "refuse", title: "Recusar", options: [.destructive]),
                UNNotificationAction(identifier: "approve", title: "Aprovar", options: []),
            ]
        case "RISK":
            // Nothing is approved from the banner: it opens the app, where the risk is held to approve.
            list = [UNNotificationAction(identifier: "risk-view", title: "Ver e segurar", options: [.foreground])]
        case "ASK":
            list = [UNTextInputNotificationAction(
                identifier: "answer",
                title: "Responder",
                options: [],
                textInputButtonTitle: "Enviar",
                textInputPlaceholder: "Sua resposta"
            )]
        case "DELIVERY":
            list = [
                UNNotificationAction(identifier: "delivery-view", title: "Ver entrega", options: [.foreground]),
                UNNotificationAction(identifier: "later", title: "Depois", options: []),
            ]
        case "TASK":
            list = [
                UNNotificationAction(identifier: "task-view", title: "Ver tarefa", options: [.foreground]),
                UNNotificationAction(identifier: "task-dismiss", title: "Agora não", options: []),
            ]
        case "HAND":
            list = [
                UNTextInputNotificationAction(
                    identifier: "hand-reply",
                    title: "Responder",
                    options: [],
                    textInputButtonTitle: "Enviar",
                    textInputPlaceholder: "Sua resposta"
                ),
                UNNotificationAction(identifier: "hand-open", title: "Abrir", options: [.foreground]),
            ]
        case "FAIL":
            list = [UNNotificationAction(identifier: "fail-view", title: "Ver o que houve", options: [.foreground])]
        case "GOAL":
            list = [UNNotificationAction(identifier: "goal-view", title: "Ver meta", options: [.foreground])]
        case "DONE":
            // The reply buttons open the app: reading happens on the watch.
            list = [
                UNNotificationAction(identifier: "read-all", title: "Ler tudo", options: [.foreground]),
                UNNotificationAction(identifier: "listen", title: "Ouvir", options: [.foreground]),
            ]
        case "DIGEST":
            list = [
                UNNotificationAction(identifier: "digest-view", title: "Ver resumo", options: [.foreground]),
                UNNotificationAction(identifier: "digest-listen", title: "Ouvir o resumo", options: [.foreground]),
                UNNotificationAction(identifier: "digest-adjust", title: "Ajustar avisos", options: [.foreground]),
            ]
        case "SKILL":
            // The decision always passes the 3 s window on the wrist.
            list = [
                UNNotificationAction(identifier: "skill-approve", title: "Aprovar", options: [.foreground]),
                UNNotificationAction(identifier: "skill-view", title: "Ver o que muda", options: [.foreground]),
            ]
        default:
            list = []
        }
        if !noMuteCategories.contains(category) {
            let title = agentName.map { "Silenciar \($0) 1 h" } ?? "Silenciar 1 h"
            list.append(UNNotificationAction(identifier: muteActionId, title: title, options: []))
        }
        return list
    }

    static func registerCategories() {
        let categories = Set(categoryIds.map {
            UNNotificationCategory(identifier: $0, actions: actions(for: $0), intentIdentifiers: [], options: [])
        })
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    @MainActor
    static func requestAndRegister() async {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { WKApplication.shared().registerForRemoteNotifications() }
    }

    @MainActor
    static func scheduleRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date(timeIntervalSinceNow: refreshInterval),
            userInfo: nil
        ) { _ in }
    }
}

/// Bridges notification callbacks (nonisolated) to the main-actor model.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let info = PushInfo(content: notification.request.content)
        return await AppModel.shared.willPresent(info)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let text = (response as? UNTextInputNotificationResponse)?.userText
        let info = PushInfo(content: response.notification.request.content, actionId: response.actionIdentifier, text: text)
        await AppModel.shared.handleNotificationResponse(info)
    }
}
