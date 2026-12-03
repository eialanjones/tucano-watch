import SwiftUI

extension Color {
    static let tucanoGreen = Color(red: 0.2, green: 0.78, blue: 0.35)
}

extension WatchAgent {
    var tint: Color { Color(hex: color) }
}
