import SwiftUI

@main
struct TucanoWatchApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared
    @State private var settings = AppSettings.shared
    @State private var speech = SpeechPlayer.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .nightInkRoot()
                .debugWristDown()
                .environment(model)
                .environment(settings)
                .environment(speech)
                .onOpenURL { model.open(url: $0) }
        }
        WKNotificationScene(controller: NotificationController.self, category: "APPROVE")
        WKNotificationScene(controller: NotificationController.self, category: "RISK")
        WKNotificationScene(controller: NotificationController.self, category: "OPEN")
        WKNotificationScene(controller: NotificationController.self, category: "ASK")
        WKNotificationScene(controller: NotificationController.self, category: "DELIVERY")
        WKNotificationScene(controller: NotificationController.self, category: "TASK")
        WKNotificationScene(controller: NotificationController.self, category: "HAND")
        WKNotificationScene(controller: NotificationController.self, category: "FAIL")
        WKNotificationScene(controller: NotificationController.self, category: "GOAL")
        WKNotificationScene(controller: NotificationController.self, category: "DONE")
        WKNotificationScene(controller: NotificationController.self, category: "DIGEST")
        WKNotificationScene(controller: NotificationController.self, category: "SKILL")
    }
}
