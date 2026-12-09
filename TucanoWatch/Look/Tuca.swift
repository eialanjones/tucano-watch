import SwiftUI

/// What Tuca is doing.
enum TucaMode: Equatable, Sendable {
    /// `flying`: off to deliver a request (tilted, fluttering). `speaking`: the lower beak opens and closes while the voice plays.
    case idle, waiting, listening, writing, delivered, offline, flying, speaking
}

/// Tuca, the toucan from the app icon, as the voice presence: a cream disc with the bird inside,
/// clipped by the disc edge. Idle it breathes and blinks; each mode changes the motion (see
/// `TucaFigure.pose`). Fills its frame; the shadow, halo, rings and "z"s spill up to 2x past it
/// without changing layout. `level` (0…1) is the live mic level; `gaze` is a unit-ish vector in
/// screen axes (x right, y down) the pupil looks toward (nil = rest look).
struct Tuca: View {
    let mode: TucaMode
    let level: Double
    let gaze: CGVector?
    let halo: Color

    init(mode: TucaMode, level: Double = 0, gaze: CGVector? = nil, halo: Color = .clear) {
        self.mode = mode
        self.level = level
        self.gaze = gaze
        self.halo = halo
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    /// When the current mode began (drives the one-shot "delivered" nod and the waiting hop).
    @State private var modeStart = Date.timeIntervalSinceReferenceDate

    private static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")

    var body: some View {
        let still = reduceMotion || isLuminanceReduced || Self.isExtension
        let target = eyeTarget
        Color.clear
            .contentShape(Circle())
            .overlay {
                GeometryReader { proxy in
                    let side = min(proxy.size.width, proxy.size.height)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
                        TucaFigure(
                            mode: mode,
                            time: still ? 0 : timeline.date.timeIntervalSinceReferenceDate,
                            since: still ? 99 : timeline.date.timeIntervalSinceReferenceDate - modeStart,
                            still: still,
                            night: isLuminanceReduced,
                            halo: halo,
                            eye: target)
                            .animation(still ? nil : .easeOut(duration: 0.15), value: target)
                    }
                    .frame(width: side * 2, height: side * 2)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onChange(of: mode) { modeStart = Date.timeIntervalSinceReferenceDate }
    }

    /// Where the pupil wants to be: look, radius and level (eased by SwiftUI, time-driven bits
    /// like the writing circles are added at draw time).
    private var eyeTarget: TucaEyeState {
        let lv = mode == .listening ? min(1, max(0, level)) : 0
        var look = gaze ?? TucaGeometry.restLook
        if mode == .listening { look = CGVector(dx: 0.12, dy: 0.12) }
        return TucaEyeState(
            lx: Double(look.dx), ly: Double(look.dy),
            pr: mode == .listening ? 9.5 + 5 * lv : Double(TucaGeometry.pupilRadius),
            circling: mode == .writing ? 1 : 0,
            level: lv)
    }
}

/// The animatable part of Tuca: look target, pupil radius, mic level and a 0…1 blend toward the
/// writing circles. Conforms to `VectorArithmetic` so SwiftUI can ease it between targets.
struct TucaEyeState: VectorArithmetic, Sendable {
    var lx: Double
    var ly: Double
    var pr: Double
    var circling: Double
    var level: Double

    static var zero: TucaEyeState { TucaEyeState(lx: 0, ly: 0, pr: 0, circling: 0, level: 0) }

    static func + (a: TucaEyeState, b: TucaEyeState) -> TucaEyeState {
        TucaEyeState(lx: a.lx + b.lx, ly: a.ly + b.ly, pr: a.pr + b.pr, circling: a.circling + b.circling, level: a.level + b.level)
    }

    static func - (a: TucaEyeState, b: TucaEyeState) -> TucaEyeState {
        TucaEyeState(lx: a.lx - b.lx, ly: a.ly - b.ly, pr: a.pr - b.pr, circling: a.circling - b.circling, level: a.level - b.level)
    }

    static func += (a: inout TucaEyeState, b: TucaEyeState) { a = a + b }
    static func -= (a: inout TucaEyeState, b: TucaEyeState) { a = a - b }

    mutating func scale(by rhs: Double) {
        lx *= rhs; ly *= rhs; pr *= rhs; circling *= rhs; level *= rhs
    }

    var magnitudeSquared: Double { lx * lx + ly * ly + pr * pr + circling * circling + level * level }
}

/// Everything the canvas needs for one frame, computed from time and mode.
private struct TucaPose: Sendable {
    enum Eye: Sendable { case open, happy, sleeping }

    var scale = 1.0
    var rotation = 0.0
    var hop = 0.0
    var eye = Eye.open
    var blink = 0.0
    var pupil = CGPoint.zero
    var pupilRadius = 10.2
    var level = 0.0
    var rings = false
    var zzs = false
    var night = false
    var waiting = false
    /// Jaw opening in degrees (0 closed), turning the lower beak around the hinge.
    var mouth = 0.0
    var still = false
    var time = 0.0
    var halo = Color.clear
}

/// The drawing. Animatable so the eye state eases; the rest is plain input.
private struct TucaFigure: View, Animatable {
    let mode: TucaMode
    let time: Double
    let since: Double
    let still: Bool
    let night: Bool
    let halo: Color
    var eye: TucaEyeState

    nonisolated var animatableData: TucaEyeState {
        get { eye }
        set { eye = newValue }
    }

    var body: some View {
        let pose = makePose()
        let canvas = Canvas { context, size in
            pose.draw(in: &context, size: size)
        }
        // Desaturate only while offline, so the normal path has no saturation pass.
        // The 0.35 s ease is dropped: switching branches swaps the view, so it could not interpolate.
        if mode == .offline {
            canvas.saturation(0.4)
        } else {
            canvas
        }
    }

    /// Port of the preview's `update`: per-mode breath, tilt, hop, nod, eye and pupil.
    private func makePose() -> TucaPose {
        let t = time, k = since
        var p = TucaPose()
        p.still = still
        p.night = night
        p.waiting = mode == .waiting || mode == .speaking
        p.time = t
        p.halo = halo
        var blinks = !still
        let breath = 1 - cos(2 * .pi * t / 4.2)
        switch mode {
        case .idle:
            p.scale = 1 + 0.02 * breath
        case .waiting:
            p.scale = 1 + 0.015 * breath
            p.rotation = -7
            let hp = k.truncatingRemainder(dividingBy: 3.2) / 0.42
            if !still, hp < 1 { p.hop = -5 * sin(.pi * hp) }
        case .listening:
            blinks = false
            p.scale = still ? 1 : 1 + 0.06 * eye.level
            p.rings = true
        case .writing:
            p.scale = 1 + 0.012 * sin(t * 5)
        case .delivered:
            p.scale = 1 + 0.02 * breath
            if k < 1.5 { p.eye = .happy; blinks = false }
            let n = k / 1.4
            if n < 1 {
                p.rotation = 11 * sin(.pi * n) * (n < 0.5 ? 1 : 0.6)
                p.hop = 2.5 * sin(.pi * n)
            }
        case .flying:
            p.scale = 1 + 0.03 * sin(t * 13)
            p.rotation = -12 + 2 * sin(t * 9)
            p.hop = still ? 0 : -2 * sin(t * 13)
            blinks = false
        case .speaking:
            p.scale = 1 + 0.012 * breath
            // A simple timed chatter, no audio metering: two slow beats overlap so it never looks mechanical.
            p.mouth = still ? 5 : 15 * max(0, 0.6 * sin(t * 10) + 0.4 * sin(t * 6.3 + 1))
        case .offline:
            p.eye = .sleeping
            blinks = false
            p.zzs = true
            p.scale = 1 + 0.025 * (1 - cos(2 * .pi * t / 6.5))
            p.rotation = 4
        }
        if blinks { p.blink = Self.blink(at: t) }

        // Pupil: eased look blended toward the writing circles, kept inside the eye.
        var lx = eye.lx, ly = eye.ly
        if eye.circling > 0 {
            lx += (cos(t * 2.6) * 0.65 - lx) * eye.circling
            ly += (-0.35 + sin(t * 2.6) * 0.3 - ly) * eye.circling
        }
        let len = hypot(lx, ly)
        if len > 1 { lx /= len; ly /= len }
        let room = max(0, Double(TucaGeometry.eyeRadius) - eye.pr - 3)
        p.pupil = CGPoint(x: Double(TucaGeometry.eyeCenter.x) + lx * room, y: Double(TucaGeometry.eyeCenter.y) + ly * room)
        p.pupilRadius = eye.pr
        p.level = eye.level
        return p
    }

    /// Blink progress 0…1…0 (eye closure) at time `t`. One blink per 4.5 s slot at a hashed
    /// offset, so gaps run 2.6–6.4 s and the result depends only on `t`.
    private static func blink(at t: Double) -> Double {
        let slot = 4.5
        let n = (t / slot).rounded(.down)
        let x = sin(n * 12.9898 + 78.233) * 43758.5453
        let offset = (x - x.rounded(.down)) * 1.9
        let bp = (t - (n * slot + offset)) / 0.17
        return bp >= 0 && bp < 1 ? sin(.pi * bp) : 0
    }
}

private extension TucaPose {
    func draw(in context: inout GraphicsContext, size: CGSize) {
        typealias G = TucaGeometry
        let unit = size.width / 400
        var g = context
        g.translateBy(x: 100 * unit, y: 100 * unit)
        g.scaleBy(x: unit, y: unit)

        let disc = G.disc()
        let head = G.circle(G.headCenter, G.headRadius)
        let eyeC = G.eyeCenter
        let upper = G.upperBeak()
        let lower = G.lowerBeak()
        let pupilDot = G.circle(pupil, CGFloat(pupilRadius))

        if night {
            TucaNight.draw(in: &g, scale: scale, rotation: rotation, hop: hop,
                           waiting: waiting, pupil: pupil, pupilRadius: pupilRadius, mouth: mouth)
            return
        }

        // Halo and soft shadow sit behind the disc and do not breathe with it.
        if halo != .clear {
            g.fill(G.circle(G.discCenter, 190), with: .radialGradient(
                Gradient(stops: [.init(color: halo.opacity(0.46), location: 0.46), .init(color: halo.opacity(0), location: 1)]),
                center: G.discCenter, startRadius: 0, endRadius: 190))
        }
        g.fill(G.circle(CGPoint(x: 100, y: 112), 104), with: .radialGradient(
            Gradient(stops: [.init(color: .black.opacity(0.3), location: 0.78), .init(color: .black.opacity(0), location: 1)]),
            center: CGPoint(x: 100, y: 112), startRadius: 0, endRadius: 104))

        if rings { drawRings(&g, disc: disc) }

        var body = g
        body.translateBy(x: 100, y: 100)
        body.scaleBy(x: scale, y: scale)
        body.translateBy(x: -100, y: -100)
        body.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: G.creamLight, location: 0),
                .init(color: G.cream, location: 0.6),
                .init(color: G.creamShade, location: 1),
            ]),
            center: CGPoint(x: 70.56, y: 55.84), startRadius: 0, endRadius: 156.4))

        // The bird, clipped to the disc; tilt, hop and nod move it inside the clip.
        var bird = body
        bird.clip(to: disc)
        bird.translateBy(x: 0, y: hop)
        bird.translateBy(x: G.headCenter.x, y: G.headCenter.y)
        bird.rotate(by: .degrees(rotation))
        bird.translateBy(x: -G.headCenter.x, y: -G.headCenter.y)

        bird.fill(head, with: .color(G.ink))
        bird.fill(head, with: .radialGradient(
            Gradient(stops: [.init(color: .white.opacity(0.07), location: 0), .init(color: .white.opacity(0), location: 1)]),
            center: CGPoint(x: 58.9, y: 89.3), startRadius: 0, endRadius: 77.7))

        switch eye {
        case .open:
            var e = bird
            e.translateBy(x: eyeC.x, y: eyeC.y)
            e.scaleBy(x: 1, y: 1 - 0.94 * blink)
            e.translateBy(x: -eyeC.x, y: -eyeC.y)
            e.fill(G.circle(eyeC, G.eyeRadius), with: .color(.white))
            e.fill(pupilDot, with: .color(G.ink))
        case .happy:
            bird.stroke(G.happyEye(), with: .color(.white), style: StrokeStyle(lineWidth: 6, lineCap: .round))
        case .sleeping:
            bird.stroke(G.sleepingEye(), with: .color(.white), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }

        // The lower beak turns around the jaw hinge: that is the whole talking motion.
        var jaw = bird
        jaw.translateBy(x: G.hinge.x, y: G.hinge.y)
        jaw.rotate(by: .degrees(mouth))
        jaw.translateBy(x: -G.hinge.x, y: -G.hinge.y)
        jaw.fill(lower, with: .color(G.red))
        bird.fill(upper, with: .color(G.orange))
        var tip = bird
        tip.clip(to: upper)
        tip.fill(G.beakTip(), with: .color(G.ink))
        tip.fill(upper, with: .linearGradient(
            Gradient(stops: [.init(color: .white.opacity(0.22), location: 0), .init(color: .white.opacity(0), location: 0.55)]),
            startPoint: CGPoint(x: 0, y: 52), endPoint: CGPoint(x: 0, y: 112.8)))

        body.stroke(G.circle(G.discCenter, G.discRadius - 0.6), with: .color(.black.opacity(0.08)), lineWidth: 1.2)

        if zzs { drawZs(&g) }
    }

    /// Three cream rings spreading out from the disc edge, like the old orb's ripples.
    func drawRings(_ g: inout GraphicsContext, disc: Path) {
        let period = 2.1
        for i in 0..<3 {
            let raw = still
                ? Double(i) / 3
                : ((time - Double(i) * 0.7).truncatingRemainder(dividingBy: period) + period).truncatingRemainder(dividingBy: period) / period
            let p = 1 - (1 - raw) * (1 - raw)
            let s = 1 + 0.75 * p + 0.08 * level
            var r = g
            r.translateBy(x: 100, y: 100)
            r.scaleBy(x: s, y: s)
            r.translateBy(x: -100, y: -100)
            r.stroke(disc, with: .color(TucaGeometry.cream.opacity(0.6 * 0.8 * (1 - raw))), lineWidth: 2.6)
        }
    }

    /// Two "z" rising up and to the right of the sleeping bird.
    func drawZs(_ g: inout GraphicsContext) {
        for i in 0..<2 {
            let p = still ? 0.3 + 0.4 * Double(i) : (time * 0.32 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let size: CGFloat = i == 0 ? 24 : 16
            let text = Text("z")
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .foregroundStyle(TucaGeometry.cream.opacity(sin(.pi * p) * 0.9))
            g.draw(text, at: CGPoint(x: 160 + 24 * p + Double(i) * 6, y: 20 - 44 * p), anchor: .bottomLeading)
        }
    }
}
