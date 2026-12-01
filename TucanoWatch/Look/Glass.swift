import SwiftUI

/// Liquid Glass surfaces for Tucano's chips, pills and buttons.
extension View {
    /// Regular Liquid Glass in `shape`.
    func tucanoGlass<S: Shape>(_ shape: S) -> some View {
        glassEffect(.regular, in: shape)
    }

    /// Regular Liquid Glass in a capsule.
    func tucanoGlass() -> some View {
        tucanoGlass(Capsule())
    }

    /// Liquid Glass tinted with a color (e.g. the agent's), optionally reacting to touch.
    func tucanoGlass<S: Shape>(_ shape: S, tint: Color?, interactive: Bool = false) -> some View {
        glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
    }
}
