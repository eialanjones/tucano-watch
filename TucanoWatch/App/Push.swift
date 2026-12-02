import UserNotifications
import WatchKit

/// Notification categories, registration and the background refresh schedule.
enum Push {
    static let refreshInterval: TimeInterval = 15 * 60

    static func registerCategories() {
        let refuse = UNNotificationAction(identifier: "refuse", title: "Recusar", options: [.destructive])
        let approve = UNNotificationAction(identifier: "approve", title: "Aprovar", options: [])
        let answer = UNTextInputNotificationAction(
            identifier: "answer",
            title: "Responder",
            options: [],
            textInputButtonTitle: "Enviar",
            textInputPlaceholder: "Sua resposta"
        )
        // The skill and reply buttons open the app: the decision always passes the 3 s window on the wrist.
        let skillApprove = UNNotificationAction(identifier: "skill-approve", title: "Aprovar", options: [.foreground])
        let skillView = UNNotificationAction(identifier: "skill-view", title: "Ver o que muda", options: [.foreground])
        let readAll = UNNotificationAction(identifier: "read-all", title: "Ler tudo", options: [.foreground])
        let listen = UNNotificationAction(identifier: "listen", title: "Ouvir", options: [.foreground])
        let categories: Set<UNNotificationCategory> = [
            UNNotificationCategory(identifier: "APPROVE", actions: [refuse, approve], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: "OPEN", actions: [], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: "ASK", actions: [answer], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: "DONE", actions: [readAll, listen], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: "SKILL", actions: [skillApprove, skillView], intentIdentifiers: [], options: []),
        ]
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
