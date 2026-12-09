import Foundation
import WatchKit

@MainActor
enum Haptics {
    static func start() { WKInterfaceDevice.current().play(.start) }
    static func stop() { WKInterfaceDevice.current().play(.stop) }
    static func click() { WKInterfaceDevice.current().play(.click) }
    static func success() { WKInterfaceDevice.current().play(.success) }
    static func failure() { WKInterfaceDevice.current().play(.failure) }
    static func notification() { WKInterfaceDevice.current().play(.notification) }

    /// Two quick taps: an answer to something the person asked has arrived. Its own feel, unlike the system alert.
    static func arrival() {
        click()
        Task {
            try? await Task.sleep(for: .milliseconds(170))
            click()
        }
    }

    /// The wrist signature of a notice group: needs you is a double tap rising, wrong is a failure, finished a
    /// success, summary a soft fall. Off when the person turned signatures off (default on).
    static func signature(_ group: HapticGroup) async {
        let stored = UserDefaults.standard.object(forKey: "settings.hapticSignatures") as? Bool
        guard stored ?? true else { return }
        let device = WKInterfaceDevice.current()
        switch group {
        case .needsYou:
            device.play(.notification)
            try? await Task.sleep(for: .milliseconds(250))
            device.play(.directionUp)
        case .wentWrong: device.play(.failure)
        case .finished: device.play(.success)
        case .summary: device.play(.directionDown)
        }
    }
}
