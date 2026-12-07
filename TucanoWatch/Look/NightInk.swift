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
        content.blur(radius: dim ? 3.5 : 0).opacity(dim ? 0.4 : 1)
    }
}

/// One `.foregroundStyle` call in both states, so the view identity never changes when the wrist moves
/// (a structural `if dim` would rebuild the whole tree and drop every `@State` and running `.task`).
private struct NightInkRoot: ViewModifier {
    @Environment(\.isLuminanceReduced) private var dim

    func body(content: Content) -> some View {
        // Concrete colors on both sides. A relative style (`.foreground`, `.primary`) set as the
        // foreground points at itself: a pushed screen resolved it in a loop until the stack overflowed.
        content.foregroundStyle(
            dim ? NightInk.moon.opacity(0.8) : Color.primary,
            dim ? NightInk.moon.opacity(0.44) : Color.secondary,
            dim ? NightInk.moon.opacity(0.3) : Color.primary.opacity(0.3)
        )
    }
}

extension View {
    /// Message text: blurred (radius 3.5) and at 0.4 opacity when the wrist is down.
    func nightPrivate() -> some View { modifier(NightPrivate()) }

    /// Root ink: when the wrist is down, `.primary/.secondary/.tertiary` text turns to moon.
    func nightInkRoot() -> some View { modifier(NightInkRoot()) }
}
