import SwiftUI

extension Color {
    /// A darker, cooler companion of an agent color, used as the second aurora tint.
    static func companion(of hex: String) -> Color {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return .auroraFallback }
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        return Color(red: r * 0.45 + 0.04, green: g * 0.4 + 0.02, blue: b * 0.55 + 0.12)
    }

    /// The second aurora tint when there is no agent, or its color cannot be read.
    static let auroraFallback = Color(red: 0.55, green: 0.12, blue: 0.1)

    /// The second aurora tint for a screen that may or may not be about an agent.
    static func aurora2(_ agent: WatchAgent?) -> Color {
        agent?.tint2 ?? .auroraFallback
    }

    static let tucanoRiskDeep = Color(red: 0.4, green: 0.03, blue: 0.07)
    static let tucanoGreen = Color(red: 0.2, green: 0.78, blue: 0.35)
}

extension WatchAgent {
    var tint: Color { Color(hex: color) }
    var tint2: Color { .companion(of: color) }
}
