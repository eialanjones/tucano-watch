import SwiftUI

/// The voice sphere: a glowing orange orb with a hot core, a specular highlight and a slowly
/// turning sheen. Idle it breathes; listening, its outline ripples like a liquid blob driven by
/// the live mic `level` (0…1) and rings spread out from it. Fills its frame; the glow and the
/// rings spill a little past it without changing layout.
struct Orb: View {
    let level: Double
    let listening: Bool

    init(level: Double, listening: Bool) {
        self.level = level
        self.listening = listening
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    private static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
    private static let orange = Color(hex: "#ff8a3d")
    private static let core0 = Color(hex: "#fff4e4")
    private static let core1 = Color(hex: "#ffc58f")
    private static let core3 = Color(hex: "#d9581a")
    private static let core4 = Color(hex: "#4a1904")

    var body: some View {
        let still = reduceMotion || isLuminanceReduced || Self.isExtension
        Color.clear
            .contentShape(Circle())
            .overlay {
                GeometryReader { proxy in
                    let side = min(proxy.size.width, proxy.size.height)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
                        sphere(radius: side * 0.45, time: still ? 0 : timeline.date.timeIntervalSinceReferenceDate, still: still)
                    }
                    .frame(width: side * 2, height: side * 2)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                .allowsHitTesting(false)
            }
    }

    private func sphere(radius r: CGFloat, time t: Double, still: Bool) -> some View {
        let level = min(1, max(0, self.level))
        let breath = still || listening ? 0 : 0.025 * (1 - cos(2 * .pi * t / 4.2))
        let swell = listening ? 0.1 * level : 0
        let scale = 1 + breath + swell
        let d = 2 * r
        return ZStack {
            // Outer glow.
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: Self.orange.opacity(0.6 + 0.25 * (listening ? level : 0)), location: 0.42),
                        .init(color: Self.orange.opacity(0.24), location: 0.62),
                        .init(color: Self.orange.opacity(0), location: 1),
                    ],
                    center: .center, startRadius: 0, endRadius: r * 2.2))
                .frame(width: r * 4.4, height: r * 4.4)

            if listening {
                ForEach(0..<3, id: \.self) { i in
                    ripple(index: i, radius: r, time: t, still: still)
                }
                .transition(.opacity)
            }

            core(radius: r, time: t)
                .frame(width: d, height: d)
                .scaleEffect(scale)
        }
        .animation(.easeOut(duration: 0.12), value: level)
        .animation(.easeInOut(duration: 0.35), value: listening)
    }

    /// The sphere itself: the blob filled with the hot radial gradient, inner light and shade,
    /// the turning sheen and the highlight, composited in one offscreen pass.
    private func core(radius r: CGFloat, time t: Double) -> some View {
        let clamped = min(1, max(0, level))
        let blob = TucanoOrbBlob(level: listening ? clamped : 0, wobble: listening ? 1 : 0, phase: t)
        return ZStack {
            blob.fill(
                RadialGradient(
                    stops: [
                        .init(color: Self.core0, location: 0),
                        .init(color: Self.core0, location: 0.05),
                        .init(color: Self.core1, location: 0.13),
                        .init(color: Self.orange, location: 0.4),
                        .init(color: Self.core3, location: 0.66),
                        .init(color: Self.core4, location: 1),
                    ],
                    center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: r * 1.95)
                .shadow(.inner(color: .black.opacity(0.5), radius: r * 0.24, x: -r * 0.19, y: -r * 0.25))
                .shadow(.inner(color: .white.opacity(0.22), radius: r * 0.17, x: r * 0.16, y: r * 0.19))
            )
            // Slowly turning sheen.
            blob.fill(AngularGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .white.opacity(0.35), location: 0.15),
                    .init(color: .clear, location: 0.3),
                    .init(color: .clear, location: 0.6),
                    .init(color: Color(red: 1, green: 220 / 255, blue: 180 / 255).opacity(0.3), location: 0.8),
                    .init(color: .clear, location: 1),
                ],
                center: .center, angle: .degrees(t.truncatingRemainder(dividingBy: 6) * 60)))
                .blendMode(.overlay)
            // Specular highlight, top-left.
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: r * 0.76, height: r * 0.44)
                .rotationEffect(.degrees(-18))
                .offset(x: -r * 0.18, y: -r * 0.54)
            // A tiny hot glint.
            Circle()
                .fill(.white.opacity(0.85))
                .frame(width: r * 0.09, height: r * 0.09)
                .offset(x: -r * 0.42, y: -r * 0.5)
                .blur(radius: r * 0.02)
        }
        .drawingGroup()
    }

    private func ripple(index i: Int, radius r: CGFloat, time t: Double, still: Bool) -> some View {
        let period = 2.1
        let raw = still ? Double(i) / 3 : ((t - Double(i) * 0.7).truncatingRemainder(dividingBy: period) + period)
            .truncatingRemainder(dividingBy: period) / period
        let p = 1 - (1 - raw) * (1 - raw) // ease out
        return Circle()
            .stroke(Color(red: 1, green: 170 / 255, blue: 110 / 255).opacity(0.55), lineWidth: max(1, r * 0.03))
            .frame(width: 2 * r, height: 2 * r)
            .scaleEffect(1 + 0.95 * p + 0.1 * level)
            .opacity(0.8 * (1 - raw))
    }
}

/// The orb's outline: a circle whose radius ripples with a few angle-based sine harmonics that
/// travel over time. `level` and `wobble` animate; `phase` (seconds) advances every frame.
private struct TucanoOrbBlob: Shape {
    var level: Double
    var wobble: Double
    var phase: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, wobble) }
        set { level = newValue.first; wobble = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let cx = Double(rect.midX), cy = Double(rect.midY)
        let base = Double(min(rect.width, rect.height)) / 2
        let amp = wobble * (0.03 + 0.1 * level)
        guard amp > 0.0005 else { return Path(ellipseIn: rect) }
        let count = 72
        let t = phase
        var pts: [CGPoint] = []
        pts.reserveCapacity(count)
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * .pi
            let w2: Double = 0.5 * sin(2 * a + 1.3 * t)
            let w3: Double = 0.32 * sin(3 * a - 1.7 * t + 1.0)
            let w5: Double = 0.18 * sin(5 * a + 2.6 * t + 2.0) * (0.4 + level)
            let wave = w2 + w3 + w5
            let r = base * (1 + amp * wave)
            pts.append(CGPoint(x: cx + r * cos(a), y: cy + r * sin(a)))
        }
        // Smooth closed curve through the samples: quadratics joined at the midpoints.
        var path = Path()
        func mid(_ i: Int) -> CGPoint {
            let p = pts[i % count], q = pts[(i + 1) % count]
            return CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
        }
        path.move(to: mid(count - 1))
        for i in 0..<count { path.addQuadCurve(to: mid(i), control: pts[i]) }
        path.closeSubpath()
        return path
    }
}
