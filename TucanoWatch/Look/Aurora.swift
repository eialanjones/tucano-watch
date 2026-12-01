import SwiftUI

/// Full-screen living background: a 3×3 mesh of the agent's colors on black whose inner points
/// drift slowly. Tint glows from the top-left, tint2 from the bottom-right, the middle and the
/// top-right stay dark so text reads. `dim` → much darker and still.
struct Aurora: View {
    let tint: Color
    let tint2: Color
    let dim: Bool

    init(tint: Color, tint2: Color, dim: Bool = false) {
        self.tint = tint
        self.tint2 = tint2
        self.dim = dim
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        let still = dim || reduceMotion || isLuminanceReduced
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { timeline in
            mesh(time: still ? 0 : timeline.date.timeIntervalSinceReferenceDate)
        }
        .background(Color.black)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.9), value: tint)
        .animation(.easeInOut(duration: 0.9), value: tint2)
        .animation(.easeInOut(duration: 0.6), value: dim)
        .allowsHitTesting(false)
    }

    private func mesh(time t: Double) -> some View {
        let k = dim || isLuminanceReduced ? 0.4 : 1.0
        func wave(_ period: Double, _ phase: Double) -> Float {
            Float(sin(2 * .pi * t / period + phase))
        }
        // Corners stay pinned; edge midpoints slide only along their own edge, so no gaps open.
        let top: Float = 0.55 + 0.12 * wave(9, 0)
        let left: Float = 0.45 + 0.12 * wave(11, 1.1)
        let midX: Float = 0.42 + 0.14 * wave(13, 0.4)
        let midY: Float = 0.5 + 0.12 * wave(9.5, 2.2)
        let right: Float = 0.55 + 0.12 * wave(10.5, 2.9)
        let bottom: Float = 0.48 + 0.14 * wave(12, 1.7)
        let points: [SIMD2<Float>] = [
            SIMD2(0, 0), SIMD2(top, 0), SIMD2(1, 0),
            SIMD2(0, left), SIMD2(midX, midY), SIMD2(1, right),
            SIMD2(0, 1), SIMD2(bottom, 1), SIMD2(1, 1),
        ]
        let colors: [Color] = [
            tint.opacity(0.92 * k), tint.opacity(0.42 * k), .black,
            tint.opacity(0.5 * k), tint.opacity(0.07 * k), tint2.opacity(0.22 * k),
            tint.opacity(0.3 * k), tint2.opacity(0.42 * k), tint2.opacity(0.85 * k),
        ]
        return MeshGradient(width: 3, height: 3, points: points, colors: colors, background: .black)
    }
}
