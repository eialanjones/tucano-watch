import SwiftUI

// INTERFACE STUB — replaced by the visual front (C).
extension View {
    func tucanoGlass<S: Shape>(_ shape: S) -> some View {
        self.glassEffect(.regular, in: shape)
    }

    func tucanoGlass() -> some View {
        tucanoGlass(Capsule())
    }
}
