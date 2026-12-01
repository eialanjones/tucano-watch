import SwiftUI

extension Color {
    /// "#rrggbb" → Color; anything else falls back to Tucano orange.
    init(hex: String) {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard s.count == 6, let v = UInt32(s, radix: 16) else {
            self = .tucanoOrange
            return
        }
        self = Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    static let tucanoOrange = Color(red: 1, green: 138 / 255, blue: 61 / 255)
    static let tucanoRisk = Color(red: 1, green: 69 / 255, blue: 58 / 255)
}
