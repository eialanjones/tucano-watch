import SwiftUI

struct DonutSlice: Identifiable {
    let id: Int
    let color: Color
    let fraction: Double
}

/// A ring split into colored slices with small gaps and round caps. `progress` 0...1 draws it in clockwise.
struct DonutRing: View {
    let slices: [DonutSlice]
    var lineWidth: CGFloat = 12
    var progress: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let radius = (side - lineWidth) / 2
            let circumference = max(1, 2 * .pi * radius)
            // Round caps stick out by half the line width; leave that plus a hair of air between slices.
            let inset = slices.count > 1 ? (lineWidth / 2 + 1.5) / circumference : 0
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: lineWidth)
                ForEach(slices) { slice in
                    let from = start(of: slice) + inset
                    let to = start(of: slice) + slice.fraction - inset
                    if to > from {
                        Circle()
                            .trim(from: from, to: to)
                            .stroke(slice.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: slices.count > 1 ? .round : .butt))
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

/// A 240-degree arc: grey track, orange fill for what was used, green band up to the pace, white tick at the pace.
/// `drawn` 0...1 grows it from empty.
struct ArcGauge: View {
    let used: Double
    let pace: Double
    var drawn: Double = 1
    var lineWidth: CGFloat = 11

    private let span = 240.0 / 360.0

    var body: some View {
        let u = min(max(used, 0), 1) * drawn
        let p = min(max(pace, 0), 1) * drawn
        ZStack {
            arc(from: 0, to: span).stroke(Color.white.opacity(0.1), style: .init(lineWidth: lineWidth, lineCap: .round))
            if p > u {
                arc(from: span * u, to: span * p)
                    .stroke(Color.tucanoGreen.opacity(0.85), style: .init(lineWidth: lineWidth, lineCap: .butt))
                    .shadow(color: Color.tucanoGreen.opacity(0.7), radius: 5)
            }
            if u > 0 {
                arc(from: 0, to: max(span * u, 0.004))
                    .stroke(
                        LinearGradient(colors: [Color(hex: "#ffc58f"), .tucanoOrange], startPoint: .leading, endPoint: .trailing),
                        style: .init(lineWidth: lineWidth, lineCap: .round)
                    )
                    .shadow(color: Color.tucanoOrange.opacity(0.6), radius: 5)
            }
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                let r = side / 2
                let angle = Angle.degrees(150 + 240 * min(max(pace, 0), 1)).radians
                Path { path in
                    path.move(to: point(side, r - lineWidth * 0.85, angle))
                    path.addLine(to: point(side, r + lineWidth * 0.85, angle))
                }
                .stroke(Color.white, style: .init(lineWidth: 2.5, lineCap: .round))
                .shadow(color: .white.opacity(0.7), radius: 3)
            }
            .opacity(drawn)
        }
        .padding(lineWidth / 2)
    }

    private func arc(from: Double, to: Double) -> some Shape {
        RotatedTrim(from: from, to: to)
    }

    private func point(_ side: CGFloat, _ radius: CGFloat, _ angle: Double) -> CGPoint {
        CGPoint(x: side / 2 + radius * cos(angle), y: side / 2 + radius * sin(angle))
    }
}

/// A circle outline trimmed to `from...to` (fractions of a turn) that starts at the lower left (150 degrees).
private struct RotatedTrim: Shape {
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

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: lineWidth)
            if let window {
                let used = min(max(window.used, 0), 1) * drawn
                if used > 0 {
                    Circle()
                        .trim(from: 0, to: max(used, 0.012))
                        .stroke(
                            window.used > window.pace + 0.03 ? Color.tucanoRisk : Color.tucanoOrange,
                            style: .init(lineWidth: lineWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
                if window.pace > 0 {
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 1.8, height: lineWidth * 1.8)
                        .offset(y: -(size - lineWidth) / 2)
                        .rotationEffect(.degrees(360 * min(window.pace, 1)))
                }
            }
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
    }
}
