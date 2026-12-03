import SwiftUI

struct DonutSlice: Identifiable {
    let id: Int
    let color: Color
    let fraction: Double
}

/// A ring of flat cut-paper slices (butt caps, a small gap between them). `progress` 0...1 draws it in clockwise.
struct DonutRing: View {
    let slices: [DonutSlice]
    var lineWidth: CGFloat = 12
    var progress: CGFloat = 1
    @Environment(\.isLuminanceReduced) private var dim

    /// Half of the gap between two slices, as a fraction of a turn (1.6 degrees).
    private let halfGap = 1.6 / 360.0

    var body: some View {
        // The inset always uses the day width, so the ring keeps its radius; only the stroke width changes.
        let width: CGFloat = dim ? 3 : lineWidth
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let inset = slices.count > 1 ? halfGap : 0
            ZStack {
                Circle().stroke(dim ? NightInk.moon.opacity(0.13) : Color.white.opacity(0.1), lineWidth: width)
                ForEach(slices) { slice in
                    let from = start(of: slice) + inset
                    let to = start(of: slice) + slice.fraction - inset
                    if to > from {
                        Circle()
                            .trim(from: from, to: to)
                            .stroke(slice.color.opacity(dim ? 0.7 : 1), style: StrokeStyle(lineWidth: width, lineCap: .butt))
                    }
                }
            }
            .padding(lineWidth / 2)
            .rotationEffect(.degrees(-90))
            .mask {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.white, lineWidth: lineWidth + 24)
                    .padding(lineWidth / 2)
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: side, height: side)
        }
    }

    private func start(of slice: DonutSlice) -> Double {
        slices.prefix(while: { $0.id != slice.id }).reduce(0) { $0 + $1.fraction }
    }
}

/// A flat 240-degree arc: grey track, orange for what was used, green up to the pace, a cream leaf at the pace.
/// `drawn` 0...1 grows it from empty.
struct ArcGauge: View {
    let used: Double
    let pace: Double
    var drawn: Double = 1
    var lineWidth: CGFloat = 11
    @Environment(\.isLuminanceReduced) private var dim

    private let span = 240.0 / 360.0

    var body: some View {
        let u = min(max(used, 0), 1) * drawn
        let p = min(max(pace, 0), 1) * drawn
        let width: CGFloat = dim ? 3 : lineWidth
        ZStack {
            arc(from: 0, to: span)
                .stroke(dim ? NightInk.moon.opacity(0.13) : Color.white.opacity(0.12), style: .init(lineWidth: width, lineCap: .butt))
            if p > u {
                if dim {
                    arc(from: span * u, to: span * p)
                        .stroke(NightInk.moon.opacity(0.4), style: .init(lineWidth: 3, lineCap: .round, dash: [0.1, 5.5]))
                } else {
                    arc(from: span * u, to: span * p)
                        .stroke(Color.tucanoGreen, style: .init(lineWidth: lineWidth, lineCap: .butt))
                }
            }
            if u > 0 {
                arc(from: 0, to: max(span * u, 0.004))
                    .stroke(dim ? NightInk.moon.opacity(0.82) : Color(hex: "#ff8c22"), style: .init(lineWidth: width, lineCap: .butt))
            }
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                let angle = Angle.degrees(150 + 240 * min(max(pace, 0), 1)).radians
                leaf(side: side, angle: angle)
                    .fill(dim ? NightInk.moon.opacity(0.9) : Color(hex: "#f1ece2"))
                if !dim {
                    leaf(side: side, angle: angle)
                        .stroke(Color.black.opacity(0.45), lineWidth: 0.8)
                }
            }
            .opacity(drawn)
        }
        .padding(lineWidth / 2)
    }

    /// A leaf about 14 pt long and 8 pt wide, pointing outward, centred on the arc at `angle`.
    private func leaf(side: CGFloat, angle: Double) -> Path {
        let r = side / 2
        let half: CGFloat = 7
        let bulge: CGFloat = 8
        let radial = CGVector(dx: cos(angle), dy: sin(angle))
        let tangent = CGVector(dx: -sin(angle), dy: cos(angle))
        func pt(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(
                x: side / 2 + (r + along) * radial.dx + across * tangent.dx,
                y: side / 2 + (r + along) * radial.dy + across * tangent.dy
            )
        }
        var path = Path()
        path.move(to: pt(-half, 0))
        path.addQuadCurve(to: pt(half, 0), control: pt(0, bulge))
        path.addQuadCurve(to: pt(-half, 0), control: pt(0, -bulge))
        path.closeSubpath()
        return path
    }

    private func arc(from: Double, to: Double) -> some Shape {
        RotatedTrim(from: from, to: to)
    }
}

/// A circle outline trimmed to `from...to` (fractions of a turn) that starts at the lower left (150 degrees).
struct RotatedTrim: Shape {
    var from: Double
    var to: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { from = newValue.first; to = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        guard to > from else { return path }
        path.addArc(
            center: center, radius: side / 2,
            startAngle: .degrees(150 + 360 * from), endAngle: .degrees(150 + 360 * to), clockwise: false
        )
        return path
    }
}

/// A small ring of one account: fill = used, white tick = pace.
struct MiniRing: View {
    let window: WatchUsageWindow?
    var size: CGFloat = 34
    var lineWidth: CGFloat = 4.5
    var drawn: Double = 1
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let trackWidth: CGFloat = dim ? 1.5 : lineWidth
        ZStack {
            Circle().stroke(dim ? NightInk.moon.opacity(0.08) : Color.white.opacity(0.12), lineWidth: trackWidth)
            if let window {
                let used = min(max(window.used, 0), 1) * drawn
                if used > 0 {
                    Circle()
                        .trim(from: 0, to: max(used, 0.012))
                        .stroke(
                            arcColor(over: window.used > window.pace + 0.03),
                            style: .init(lineWidth: dim ? 2 : lineWidth, lineCap: .butt)
                        )
                        .rotationEffect(.degrees(-90))
                }
                if window.pace > 0 {
                    Capsule()
                        .fill(dim ? NightInk.moon.opacity(0.85) : Color.white)
                        .frame(width: dim ? 1.5 : 1.8, height: lineWidth * 1.8)
                        .offset(y: -(size - lineWidth) / 2)
                        .rotationEffect(.degrees(360 * min(window.pace, 1)))
                }
            }
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
    }

    private func arcColor(over: Bool) -> Color {
        if dim { return over ? NightInk.ember : NightInk.moon.opacity(0.7) }
        return over ? Color.tucanoRisk : Color.tucanoOrange
    }
}
