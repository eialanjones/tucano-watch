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
}
