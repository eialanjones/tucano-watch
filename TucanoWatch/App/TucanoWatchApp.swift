import SwiftUI

// PLACEHOLDER — replaced by the app front (B).
@main
struct TucanoWatchApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                Aurora(tint: .tucanoOrange, tint2: .red)
                Orb(level: 0, listening: false).frame(width: 100, height: 100)
            }
        }
    }
}
