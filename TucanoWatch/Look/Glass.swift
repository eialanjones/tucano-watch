import SwiftUI

/// Liquid Glass surfaces for Tucano's chips, pills and buttons.
/// With the wrist down (Always On) the glass becomes a black shape with a thin moon rim.
private struct TucanoGlass<S: Shape>: ViewModifier {
    @Environment(\.isLuminanceReduced) private var dim
    let shape: S
    let tint: Color?
    let interactive: Bool

    /// Same view structure in both states (only values change), so the wrist moving never rebuilds the tree.
    func body(content: Content) -> some View {
        let glass: Glass = dim
            ? .identity
            : (tint == nil && !interactive ? .regular : .regular.tint(tint).interactive(interactive))
        return content
            .background(shape.fill(NightInk.black).opacity(dim ? 1 : 0))
            .glassEffect(glass, in: shape)
            .overlay(shape.stroke(NightInk.moon.opacity(0.17), lineWidth: 0.8).opacity(dim ? 1 : 0))
    }
}

extension View {
    /// Regular Liquid Glass in `shape`.
    func tucanoGlass<S: Shape>(_ shape: S) -> some View {
        modifier(TucanoGlass(shape: shape, tint: nil, interactive: false))
    }

    /// Regular Liquid Glass in a capsule.
    func tucanoGlass() -> some View {
        tucanoGlass(Capsule())
    }

    /// Liquid Glass tinted with a color (e.g. the agent's), optionally reacting to touch.
    func tucanoGlass<S: Shape>(_ shape: S, tint: Color?, interactive: Bool = false) -> some View {
        modifier(TucanoGlass(shape: shape, tint: tint, interactive: interactive))
    }
}
