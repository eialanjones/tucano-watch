import UserNotifications
import WatchKit

@MainActor
final class AppDelegate: NSObject, WKApplicationDelegate {
    private let router = NotificationRouter()

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = router
        Push.registerCategories()
        Push.scheduleRefresh()
        Task { await AppModel.shared.bootstrapPush() }
    }

    func didRegisterForRemoteNotifications(withDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { await AppModel.shared.receivePushToken(token) }
    }

    func didFailToRegisterForRemoteNotificationsWithError(_ error: Error) {}

    func didReceiveRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> WKBackgroundFetchResult {
        await AppModel.shared.refresh()
        return .newData
    }

    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if task is WKApplicationRefreshBackgroundTask {
                Task { @MainActor in
                    await AppModel.shared.refresh()
                    Push.scheduleRefresh()
                    task.setTaskCompletedWithSnapshot(false)
                }
            } else {
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}
