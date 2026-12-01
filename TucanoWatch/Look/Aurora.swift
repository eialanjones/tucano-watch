import SwiftUI

// INTERFACE STUB — replaced by the visual front (C).
struct Aurora: View {
    let tint: Color
    let tint2: Color
    let dim: Bool

    init(tint: Color, tint2: Color, dim: Bool = false) {
        self.tint = tint
        self.tint2 = tint2
        self.dim = dim
    }

    var body: some View {
        LinearGradient(colors: [tint.opacity(dim ? 0.25 : 0.5), tint2.opacity(0.3), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}
