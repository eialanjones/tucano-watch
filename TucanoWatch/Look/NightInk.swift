import SwiftUI

/// "Mata ao luar": the wrist-down (Always On) look. One moonlight ink for everything, except the single
/// thing waiting on the person, which stays ember orange. Layout never changes, only ink.
/// Only uses `Shared` types so it also compiles into the widget extension.
enum NightInk {
    static let moon = Color(hex: "#d9d2c3")
    static let ember = Color.tucanoOrange
    static let black = Color(hex: "#060606")

    /// Text colour: `day` when the wrist is up, moon at 0.8 when down.
    static func text(_ dim: Bool, _ day: Color) -> Color {
        dim ? moon.opacity(0.8) : day
    }

    /// Line/fill colour: `day` when up, moon at `a` (default 0.17) when down.
    static func line(_ dim: Bool, _ day: Color, _ a: Double = 0.17) -> Color {
        dim ? moon.opacity(a) : day
    }
}

private struct NightPrivate: ViewModifier {
    @Environment(\.isLuminanceReduced) private var dim

    func body(content: Content) -> some View {
        if dim {
            content.blur(radius: 3.5).opacity(0.4)
        } else {
            content
        }
    }
}

private struct NightInkRoot: ViewModifier {
    @Environment(\.isLuminanceReduced) private var dim

    func body(content: Content) -> some View {
        if dim {
            content.foregroundStyle(NightInk.moon.opacity(0.8), NightInk.moon.opacity(0.44), NightInk.moon.opacity(0.3))
        } else {
            content
        }
    }
}

extension View {
    /// Message text: blurred (radius 3.5) and at 0.4 opacity when the wrist is down.
    func nightPrivate() -> some View { modifier(NightPrivate()) }

    /// Root ink: when the wrist is down, `.primary/.secondary/.tertiary` text turns to moon.
    func nightInkRoot() -> some View { modifier(NightInkRoot()) }
}
