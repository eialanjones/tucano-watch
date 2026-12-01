import SwiftUI

@main
struct TucanoWatchApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
        }
        WKNotificationScene(controller: NotificationController.self, category: "APPROVE")
        WKNotificationScene(controller: NotificationController.self, category: "OPEN")
        WKNotificationScene(controller: NotificationController.self, category: "ASK")
        WKNotificationScene(controller: NotificationController.self, category: "DONE")
    }
}
