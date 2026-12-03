import SwiftUI

/// Full-screen background: a window onto the forest the toucan lives in. Flat cut-paper layers
/// (sky gradient, far canopy, mid and near leaves, leaves hanging from the top-left) coloured by the
/// real hour. `focus` sinks the foliage so the toucan is the only thing in focus; `offline` fogs and
/// desaturates; `rustle` shakes the leaves for ~1.6 s from that date.
struct ForestBackground: View {
    let focus: Bool
    let offline: Bool
    let rustle: Date?

    init(focus: Bool = false, offline: Bool = false, rustle: Date? = nil) {
        self.focus = focus
        self.offline = offline
        self.rustle = rustle
        _sinkFrom = State(initialValue: focus ? 1 : 0)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    /// Foliage sink (0…1) at the moment `focus` last changed, plus when, so the Canvas can ease it.
    @State private var sinkFrom: Double
    @State private var sinkSince: Date = .distantPast

    private static let sinkDuration = 0.4
    private static let rustleDuration = 1.6

    var body: some View {
        let still = reduceMotion || isLuminanceReduced
        Group {
            if still {
                TimelineView(.everyMinute) { scene($0.date, still: true) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { scene($0.date, still: false) }
            }
        }
        .overlay(Color(hex: "#9aa3ad").opacity(offline ? 0.22 : 0))
        .saturation(offline ? 0.4 : 1)
        .animation(.easeInOut(duration: 0.6), value: offline)
        .background(Color.black)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: focus) { _, _ in
            let now = Date()
            sinkFrom = sink(at: now)
            sinkSince = now
        }
    }

    /// Eased foliage sink at a date: moves from `sinkFrom` toward the current target in 0.4 s.
    private func sink(at date: Date) -> Double {
        let target: Double = focus ? 1 : 0
        let p = min(max(date.timeIntervalSince(sinkSince) / Self.sinkDuration, 0), 1)
        return sinkFrom + (target - sinkFrom) * (p * p * (3 - 2 * p))
    }

    private func scene(_ date: Date, still: Bool) -> some View {
        let wristDown = isLuminanceReduced
        let palette = wristDown ? ForestPalette.wristDown : ForestPalette.at(hour: ForestPalette.hour(of: date))
        let t = date.timeIntervalSinceReferenceDate
        let sinkNow = still ? (focus ? 1 : 0) : sink(at: date)
        let age = rustle.map { date.timeIntervalSince($0) }
        let rustleAge = (age ?? -1) >= 0 && (age ?? 9) < Self.rustleDuration ? age : nil
        return Canvas { context, size in
            Self.draw(&context, size: size, palette: palette, t: t, still: still, sink: sinkNow, rustleAge: rustleAge,
                      wristDown: wristDown)
        }
    }

    // MARK: Geometry (211×257 design space)

    private struct Leaf {
        let x: Double, y: Double, angle: Double, len: Double, w: Double, phase: Double
    }

    private static func leaves(_ rows: [[Double]]) -> [Leaf] {
        rows.map { Leaf(x: $0[0], y: $0[1], angle: $0[2], len: $0[3], w: $0[4], phase: $0[5]) }
    }

    private static let mid = leaves([
        [4, 266, 4, 150, 24, 0], [-6, 246, 36, 116, 28, 1.3], [207, 266, -4, 150, 24, 2.1], [217, 246, -36, 116, 28, 0.7],
    ])
    private static let near = leaves([
        [-8, 262, 60, 112, 34, 0.4], [10, 272, 28, 98, 30, 1.9], [219, 262, -60, 112, 34, 2.6], [201, 272, -28, 98, 30, 1.1],
    ])
    private static let hang = leaves([
        [-6, -4, 140, 86, 22, 0.9], [-10, 24, 116, 70, 19, 2.4], [26, -8, 164, 58, 15, 1.6],
    ])
    private static let canopy: [(x: Double, y: Double, r: Double)] = [
        (0, 214, 34), (34, 222, 30), (66, 212, 36), (104, 224, 32), (140, 214, 36), (176, 222, 30), (210, 212, 34),
    ]
    private static let stars: [(x: Double, y: Double, r: Double, phase: Double)] = (0..<16).map { (i: Int) -> (x: Double, y: Double, r: Double, phase: Double) in
        let x = Double((i * 61) % 197 + 7)
        let y = Double((i * 37) % 96 + 8)
        let r = 0.5 + Double(i % 3) * 0.35
        return (x: x, y: y, r: r, phase: Double(i) * 0.9)
    }
    private static let flies: [(x: Double, y: Double, phase: Double)] = (0..<5).map { (i: Int) -> (x: Double, y: Double, phase: Double) in
        let x = 30 + Double(i) * 38
        let y = 150 + Double(i % 2) * 30
        return (x: x, y: y, phase: Double(i) * 1.7)
    }

    /// Pointed leaf, base at the origin, tip straight up.
    private static func leafPath(_ len: Double, _ w: Double) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -len), control: CGPoint(x: w, y: -len * 0.42))
        p.addQuadCurve(to: .zero, control: CGPoint(x: -w, y: -len * 0.42))
        p.closeSubpath()
        return p
    }

    private static func ribPath(_ len: Double) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -4))
        p.addLine(to: CGPoint(x: 0, y: -len * 0.9))
        return p
    }

    // MARK: Drawing

    private static func draw(_ ctx: inout GraphicsContext, size: CGSize, palette: ForestPalette, t: Double,
                             still: Bool, sink: Double, rustleAge: Double?, wristDown: Bool) {
        let scale = max(size.width / 211, size.height / 257)
        ctx.translateBy(x: (size.width - 211 * scale) / 2, y: (size.height - 257 * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)

        // Sky.
        let sky = Gradient(stops: [.init(color: palette.sky1, location: 0), .init(color: palette.sky2, location: 0.72)])
        ctx.fill(Path(CGRect(x: 0, y: 0, width: 211, height: 257)),
                 with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 257)))

        // Darken the lower sky behind the white text (not in the wrist-down palette).
        if !wristDown {
            let shade = Gradient(stops: [
                .init(color: .black.opacity(0), location: 0.42),
                .init(color: .black.opacity(0.42), location: 0.82),
                .init(color: .black.opacity(0.5), location: 1),
            ])
            ctx.fill(Path(CGRect(x: 0, y: 0, width: 211, height: 257)),
                     with: .linearGradient(shade, startPoint: .zero, endPoint: CGPoint(x: 0, y: 257)))
        }

        // Stars (off in Always On).
        if palette.stars > 0.001 {
            for s in stars {
                let twinkle = still ? 0.6 : 0.45 + 0.55 * abs(sin(t * 0.7 + s.phase))
                ctx.fill(Path(ellipseIn: CGRect(x: s.x - s.r, y: s.y - s.r, width: s.r * 2, height: s.r * 2)),
                         with: .color(.white.opacity(palette.stars * twinkle)))
            }
        }

        // Foliage: far canopy, mid and near leaves; steps back when focused.
        var fol = ctx
        fol.translateBy(x: 0, y: sink * 14)
        for c in canopy {
            fol.fill(Path(ellipseIn: CGRect(x: c.x - c.r, y: c.y - c.r, width: c.r * 2, height: c.r * 2)),
                     with: .color(palette.far))
        }
        fol.fill(Path(CGRect(x: 0, y: 222, width: 211, height: 40)), with: .color(palette.far))
        drawLeaves(mid, in: &fol, fill: palette.mid, rib: palette.rib, t: t, still: still, rustleAge: rustleAge)
        drawLeaves(near, in: &fol, fill: palette.near, rib: palette.rib, t: t, still: still, rustleAge: rustleAge)

        // Hanging leaves stay put.
        drawLeaves(hang, in: &ctx, fill: palette.near, rib: palette.rib, t: t, still: still, rustleAge: rustleAge)

        // Fireflies (off in Always On).
        if palette.flies > 0.001 && !still {
            for f in flies {
                let cx = f.x + sin(t * 0.4 + f.phase) * 14
                let cy = f.y + cos(t * 0.33 + f.phase) * 10
                let a = palette.flies * (0.35 + 0.65 * max(0, sin(t * 1.3 + f.phase * 2)))
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.6, y: cy - 1.6, width: 3.2, height: 3.2)),
                         with: .color(Color(hex: "#ffd27a").opacity(a)))
            }
        }
    }

    private static func drawLeaves(_ list: [Leaf], in ctx: inout GraphicsContext, fill: Color, rib: Color,
                                   t: Double, still: Bool, rustleAge: Double?) {
        let ribStyle = StrokeStyle(lineWidth: 1.6, lineCap: .round)
        for l in list {
            var sway = 0.0
            if !still {
                sway = 1.6 * sin(0.55 * t + l.phase)
                if let age = rustleAge { sway += 7 * exp(-3.2 * age) * sin(9 * t + l.phase) }
            }
            var c = ctx
            c.translateBy(x: l.x, y: l.y)
            c.rotate(by: .degrees(l.angle + sway))
            c.fill(leafPath(l.len, l.w), with: .color(fill))
            c.stroke(ribPath(l.len), with: .color(rib), style: ribStyle)
        }
    }
}
