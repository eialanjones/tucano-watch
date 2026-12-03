import SwiftUI

/// Static geometry and drawing of the forest (211×257 design space), ported from the preview's scene.js.
enum ForestCanvas {
    /// Everything one frame needs besides the palette.
    struct Frame {
        var t: Double
        var still: Bool
        var wristDown: Bool
        var lift: Double
        var pan: Double
        var sink: Double      // 0…1 foliage sink (focus)
        var focus: Double     // 0…1, same as sink (hanging leaves lift 6 with it)
        var read: Double      // 0…1 reading scrim
        var storm: Double
        var lightStrength: Double
        var light: Color?
        var rustleAge: Double?
        var burstAge: Double?
    }

    // MARK: Geometry

    private struct Leaf {
        let x: Double, y: Double, angle: Double, phase: Double
        /// Outline and midrib, built once in the leaf's own space (base at the origin).
        let body: Path, rib: Path
    }

    private static func leaves(_ rows: [[Double]]) -> [Leaf] {
        rows.map { row in
            let len = row[3], w = row[4]
            return Leaf(x: row[0], y: row[1], angle: row[2], phase: row[5], body: leafPath(len, w), rib: ribPath(len))
        }
    }

    // Paths are immutable once these arrays are built, so sharing them across isolation domains is safe.
    private static let mid = leaves([
        [4, 266, 4, 150, 24, 0], [-6, 246, 36, 116, 28, 1.3], [207, 266, -4, 150, 24, 2.1], [217, 246, -36, 116, 28, 0.7],
    ])
    private static let near = leaves([
        [-8, 262, 60, 112, 34, 0.4], [10, 272, 28, 98, 30, 1.9], [219, 262, -60, 112, 34, 2.6], [201, 272, -28, 98, 30, 1.1],
    ])
    private static let hang = leaves([
        [-6, -4, 140, 86, 22, 0.9], [-10, 24, 116, 70, 19, 2.4], [26, -8, 164, 58, 15, 1.6],
    ])
    private static let hangR = leaves([
        [217, -4, -140, 86, 22, 1.2], [221, 24, -116, 70, 19, 0.3], [185, -8, -164, 58, 15, 2.0],
    ])
    private static let canopy: [(x: Double, y: Double, r: Double)] = [
        (0, 214, 34), (34, 222, 30), (66, 212, 36), (104, 224, 32), (140, 214, 36), (176, 222, 30), (210, 212, 34),
    ]
    private static let stars: [(x: Double, y: Double, r: Double, phase: Double)] = (0..<16).map { (i: Int) -> (x: Double, y: Double, r: Double, phase: Double) in
        (x: Double((i * 61) % 197 + 7), y: Double((i * 37) % 96 + 8), r: 0.5 + Double(i % 3) * 0.35, phase: Double(i) * 0.9)
    }
    private static let flies: [(x: Double, y: Double, phase: Double)] = (0..<5).map { (i: Int) -> (x: Double, y: Double, phase: Double) in
        (x: 30 + Double(i) * 38, y: 150 + Double(i % 2) * 30, phase: Double(i) * 1.7)
    }
    private static let rain: [(x: Double, y: Double, len: Double, v: Double)] = (0..<26).map { (i: Int) -> (x: Double, y: Double, len: Double, v: Double) in
        (x: Double((i * 47) % 211), y: Double((i * 83) % 257), len: 10 + Double(i % 4) * 4, v: 0.6 + Double(i % 3) * 0.25)
    }
    private static let burst: [(x: Double, delay: Double, v: Double, phase: Double)] = (0..<16).map { (i: Int) -> (x: Double, delay: Double, v: Double, phase: Double) in
        (x: 14 + Double((i * 53) % 183), delay: 0.12 * Double(i % 6), v: 0.8 + Double(i % 4) * 0.2, phase: Double(i) * 1.3)
    }
    private static let burstDuration = 2.2
    private static let rainColor = Color(hex: "#ffb3a6")
    private static let fireflyColor = Color(hex: "#ffd27a")
    private static let burstGlowColor = Color(hex: "#d9ff9e")
    private static let burstCoreColor = Color(hex: "#f4ffd8")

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

    private static func dot(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    // MARK: Drawing

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, palette: ForestPalette, frame f: Frame) {
        let scale = max(size.width / 211, size.height / 257)
        ctx.translateBy(x: (size.width - 211 * scale) / 2, y: (size.height - 257 * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
        let full = Path(CGRect(x: 0, y: 0, width: 211, height: 257))

        // Sky.
        let sky = Gradient(stops: [.init(color: palette.sky1, location: 0), .init(color: palette.sky2, location: 0.72)])
        ctx.fill(full, with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 257)))

        // Darken the lower sky behind the white text (not in the wrist-down palette).
        if !f.wristDown {
            let shade = Gradient(stops: [
                .init(color: .black.opacity(0), location: 0.42),
                .init(color: .black.opacity(0.42), location: 0.82),
                .init(color: .black.opacity(0.5), location: 1),
            ])
            ctx.fill(full, with: .linearGradient(shade, startPoint: .zero, endPoint: CGPoint(x: 0, y: 257)))
        }

        // Stars (off in Always On).
        if palette.stars > 0.001 {
            var c = ctx
            c.translateBy(x: -f.pan * 16, y: f.lift * 10)
            for s in stars {
                let twinkle = f.still ? 0.6 : 0.45 + 0.55 * abs(sin(f.t * 0.7 + s.phase))
                c.fill(dot(s.x, s.y, s.r), with: .color(.white.opacity(palette.stars * twinkle)))
            }
        }

        // An agent's light falling from the top-left.
        var rib = palette.rib
        if let light = f.light, f.lightStrength > 0.01, !f.wristDown {
            let a = min(f.lightStrength * (0.42 + 0.3 * palette.stars), 0.55)
            let glow = Gradient(colors: [light.opacity(a), light.opacity(0)])
            ctx.fill(full, with: .radialGradient(glow, center: CGPoint(x: 0.12 * 211, y: 0.02 * 257),
                                                 startRadius: 0, endRadius: 0.85 * 257))
            rib = rib.mix(with: light, by: 0.45 * f.lightStrength)
        }

        let sway = Sway(t: f.t, still: f.still, storm: f.storm, rustleAge: f.rustleAge)

        // Far canopy, mid and near leaves: each layer drifts with the camera and steps back when focused.
        var far = ctx
        far.translateBy(x: -f.pan * 30, y: f.lift * 20 + f.sink * 14)
        for c in canopy { far.fill(dot(c.x, c.y, c.r), with: .color(palette.far)) }
        far.fill(Path(CGRect(x: 0, y: 222, width: 211, height: 90)), with: .color(palette.far))

        var midLayer = ctx
        midLayer.translateBy(x: -f.pan * 70, y: f.lift * 46 + f.sink * 14)
        drawLeaves(mid, in: &midLayer, fill: palette.mid, rib: rib, sway: sway)

        var nearLayer = ctx
        nearLayer.translateBy(x: -f.pan * 110, y: f.lift * 64 + f.sink * 14)
        drawLeaves(near, in: &nearLayer, fill: palette.near, rib: rib, sway: sway)

        // Hanging branches: the left one leaves with the climb, the right one arrives with the walk.
        let hangY = f.lift * 95 - f.focus * 6
        let hangOpacity = min(max(1 - f.lift * 1.1, 0), 1)
        if hangOpacity > 0.001 {
            var c = ctx
            c.translateBy(x: -f.pan * 130, y: hangY)
            c.opacity = hangOpacity
            drawLeaves(hang, in: &c, fill: palette.near, rib: rib, sway: sway)
        }
        let hangROpacity = min(max(f.pan * (1 - f.lift), 0), 1)
        if hangROpacity > 0.001 {
            var c = ctx
            c.translateBy(x: (1 - f.pan) * 120, y: hangY)
            c.opacity = hangROpacity
            drawLeaves(hangR, in: &c, fill: palette.near, rib: rib, sway: sway)
        }

        // Rain (storm only).
        if f.storm > 0.001 && !f.still && !f.wristDown {
            var line = Path()
            for r in rain {
                let y = (r.y + f.t * 260 * r.v).truncatingRemainder(dividingBy: 300) - 30
                let x = r.x - (y + 30) * 0.22
                line.move(to: CGPoint(x: x, y: y))
                line.addLine(to: CGPoint(x: x - r.len * 0.22, y: y + r.len))
            }
            ctx.stroke(line, with: .color(rainColor.opacity(f.storm * 0.55)),
                       style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
        }

        // Fireflies (off in Always On).
        if palette.flies > 0.001 && !f.still {
            for fl in flies {
                let cx = fl.x + sin(f.t * 0.4 + fl.phase) * 14 - f.pan * 60
                let cy = fl.y + cos(f.t * 0.33 + fl.phase) * 10 + f.lift * 50
                let a = palette.flies * (0.35 + 0.65 * max(0, sin(f.t * 1.3 + fl.phase * 2)))
                ctx.fill(dot(cx, cy, 1.6), with: .color(fireflyColor.opacity(a)))
            }
        }

        // "It worked": fireflies rise from the leaves.
        if let age = f.burstAge, !f.still, !f.wristDown {
            for b in burst {
                let k = (age - b.delay) / burstDuration
                guard k >= 0, k <= 1 else { continue }
                let y = 236 - 190 * b.v * (1 - (1 - k) * (1 - k))
                let x = b.x + sin(f.t * 2.2 + b.phase) * 9
                let a = sin(Double.pi * k) * 0.95
                ctx.fill(dot(x, y, 5), with: .color(burstGlowColor.opacity(0.22 * a)))
                ctx.fill(dot(x, y, 1.9), with: .color(burstCoreColor.opacity(a)))
            }
        }

        // Reading scrim over the whole forest.
        if f.read > 0.001 {
            ctx.fill(full, with: .color(.black.opacity(0.34 * f.read)))
        }
    }

    /// Leaf sway shared by every layer in a frame: gentle by default, harder in a storm or a rustle.
    private struct Sway {
        let t: Double
        let still: Bool
        let amp: Double
        let speed: Double
        let rustleAge: Double?

        init(t: Double, still: Bool, storm: Double, rustleAge: Double?) {
            self.t = t; self.still = still; self.rustleAge = rustleAge
            amp = 1.6 * (1 + 2.2 * storm)
            speed = 0.55 * (1 + 1.6 * storm)
        }

        func angle(phase: Double) -> Double {
            guard !still else { return 0 }
            var s = amp * sin(speed * t + phase)
            if let age = rustleAge { s += 7 * exp(-3.2 * age) * sin(9 * t + phase) }
            return s
        }
    }

    private static func drawLeaves(_ list: [Leaf], in ctx: inout GraphicsContext, fill: Color, rib: Color, sway: Sway) {
        let ribStyle = StrokeStyle(lineWidth: 1.6, lineCap: .round)
        for l in list {
            var c = ctx
            c.translateBy(x: l.x, y: l.y)
            c.rotate(by: .degrees(l.angle + sway.angle(phase: l.phase)))
            c.fill(l.body, with: .color(fill))
            c.stroke(l.rib, with: .color(rib), style: ribStyle)
        }
    }
}
