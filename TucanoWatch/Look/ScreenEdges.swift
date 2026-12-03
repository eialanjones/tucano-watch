import SwiftUI

/// Where controls sit near the edge of the screen, so they clear the rounded corners on every watch
/// (40 mm SE to 49 mm Ultra). One rule for every screen.
enum ScreenEdges {
    /// From the left/right physical edge to a control in the top or bottom band.
    static let side: CGFloat = 10
    /// From the physical bottom edge to the bottom control row.
    static let bottom: CGFloat = 8
    /// From the physical top edge to a corner control (back/close), level with the clock.
    static let top: CGFloat = 6
    /// Extra room under the top safe area so a full-width element clears the system clock.
    static let belowClock: CGFloat = 9
}

extension View {
    /// Pins a row of controls to the physical bottom edge, inset to clear the corners, over a fade so text
    /// scrolling underneath never runs into the buttons.
    func bottomDock<Dock: View>(@ViewBuilder _ dock: () -> Dock) -> some View {
        overlay(alignment: .bottom) {
            dock()
                .padding(.horizontal, ScreenEdges.side)
                .padding(.top, 18)
                .padding(.bottom, ScreenEdges.bottom)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .center))
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
