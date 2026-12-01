import Foundation

/// One frame of an avatar's motion. Every field is a number so two poses blend into a third.
struct AvatarPose: Sendable, Equatable {
    /// View rotation (radians): yaw about the vertical axis, pitch about the horizontal one.
    var yaw = AvatarMotion.baseYaw
    var pitch = AvatarMotion.basePitch
    /// In-plane lean, degrees, about the base of the body.
    var roll = 0.0
    /// Vertical offset in viewBox units (negative = up).
    var lift = 0.0
    /// Squash and stretch about the base of the body.
    var sx = 1.0
    var sy = 1.0
    /// Where the eyes look, −1…1 per axis (x right, y down).
    var gazeX = 0.0
    var gazeY = 0.0
    /// 0 = open, 1 = closed.
    var blink = 0.0
    var squintL = 0.0
    var squintR = 0.0
    /// Eye shape weights: 0/0 = the plain pill, arc 1 = happy arc, slit 1 = waiting slit.
    var arc = 0.0
    var slit = 0.0
    /// Ribbons: presence 0…1, layout (0 = a working hoop, 1 = a celebration cage) and how far
    /// the turn has carried them round (radians, signed, not wrapped).
    var ribbons = 0.0
    var cage = 0.0
    var sweep = 0.0
    /// How far the body has given way to the "!" of a blocked bot, 0…1.
    var bang = 0.0

    /// Part way from `a` to `b` (t 0…1). Ribbons keep the layout of the side that shows them.
    static func blend(_ a: AvatarPose, _ b: AvatarPose, _ t: Double) -> AvatarPose {
        let k = min(1, max(0, t))
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * k }
        var out = AvatarPose()
        out.yaw = m(a.yaw, b.yaw); out.pitch = m(a.pitch, b.pitch)
        out.roll = m(a.roll, b.roll); out.lift = m(a.lift, b.lift)
        out.sx = m(a.sx, b.sx); out.sy = m(a.sy, b.sy)
        out.gazeX = m(a.gazeX, b.gazeX); out.gazeY = m(a.gazeY, b.gazeY)
        out.blink = m(a.blink, b.blink)
        out.squintL = m(a.squintL, b.squintL); out.squintR = m(a.squintR, b.squintR)
        out.arc = m(a.arc, b.arc); out.slit = m(a.slit, b.slit)
        out.ribbons = m(a.ribbons, b.ribbons)
        let both = a.ribbons > 0 && b.ribbons > 0
        out.sweep = both ? m(a.sweep, b.sweep) : (a.ribbons > 0 ? a.sweep : b.sweep)
        out.cage = both ? m(a.cage, b.cage) : (a.ribbons > 0 ? a.cage : b.cage)
        out.bang = m(a.bang, b.bang)
        return out
    }
}

/// Deterministic pose model, ported from open-bot-avatar's motion.ts: a pure function of
/// (seed, time, state, mood, state age). No randomness per frame, so any frame can be redrawn.
enum AvatarMotion {
    static let baseYaw = -0.3
    static let basePitch = 0.2
    /// How long a change of state or mood eases in, seconds.
    static let blendSeconds = 0.42
    /// A `done` celebration: the turn plus drawing the ribbons back in, and a whole cycle.
    static let doneTurn = 3.87
    static let doneCycle = 6.2

    private static let tau = 2 * Double.pi

    /// The animation clock's zero. Kept recent so slot indices stay small: `Int` is 32-bit on
    /// arm64_32 watches.
    static let epoch = Date()

    // MARK: Noise

    /// FNV-1a over UTF-16 code units, as the original hashes avatar ids.
    static func hash(_ s: String) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for unit in s.utf16 {
            h ^= UInt32(unit)
            h = h &* 16_777_619
        }
        return h
    }

    /// Stateless hash noise in [0, 1). Wrapping arithmetic only: never traps.
    static func noise(_ seed: UInt32, _ n: Int) -> Double {
        let ni = UInt32(bitPattern: Int32(truncatingIfNeeded: n))
        var h = seed ^ (ni &* 0x9E37_79B1)
        h = (h ^ (h >> 16)) &* 0x85EB_CA6B
        h = (h ^ (h >> 13)) &* 0xC2B2_AE35
        h ^= h >> 16
        return Double(h) / 4_294_967_296
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }

    static func smooth(_ u: Double) -> Double {
        let x = clamp(u, 0, 1)
        return x * x * (3 - 2 * x)
    }

    private static func slot(_ t: Double, _ length: Double) -> Int {
        let s = (t / length).rounded(.down)
        return s.isFinite ? Int(clamp(s, -2e9, 2e9)) : 0
    }

    private static func positiveMod(_ t: Double, _ m: Double) -> Double {
        let r = t.truncatingRemainder(dividingBy: m)
        return r < 0 ? r + m : r
    }

    // MARK: Eyes

    /// Blink closure 0…1: one blink per 4.2 s slot at a seeded offset, 20% of them doubled.
    static func blink(seed: UInt32, t: Double) -> Double {
        let length = 4.2, duration = 0.19
        let s = slot(t, length)
        var closure = 0.0
        for k in [s - 1, s] {
            let start = Double(k) * length + 0.5 + noise(seed, k &* 2) * 2.9
            let starts = noise(seed, k &* 2 &+ 1) > 0.8 ? [start, start + 0.34] : [start]
            for b in starts {
                let u = (t - b) / duration
                if u > 0 && u < 1 { closure = max(closure, sin(.pi * u)) }
            }
        }
        return closure
    }

    /// Idle eye wander: short holds between quick saccades, centred more often than not.
    static func wander(seed: UInt32, t: Double) -> (Double, Double) {
        let length = 1.9
        let s = slot(t, length)
        func target(_ k: Int) -> (Double, Double) {
            if noise(seed, 1000 &+ k &* 3) < 0.4 { return (0, 0) }
            return ((noise(seed, 1001 &+ k &* 3) * 2 - 1) * 0.6, (noise(seed, 1002 &+ k &* 3) * 2 - 1) * 0.35)
        }
        let a = target(s - 1), b = target(s)
        let e = smooth((t - Double(s) * length) / 0.16)
        return (a.0 + (b.0 - a.0) * e, a.1 + (b.1 - a.1) * e)
    }

    /// Working: the eyes dart from one thing to the next every 0.62 s, mostly down at the work.
    static func dart(seed: UInt32, t: Double) -> (Double, Double) {
        let length = 0.62
        let s = slot(t, length)
        func target(_ k: Int) -> (Double, Double) {
            ((noise(seed, 2001 &+ k &* 3) * 2 - 1) * 0.8, 0.1 + noise(seed, 2002 &+ k &* 3) * 0.5)
        }
        let a = target(s - 1), b = target(s)
        let e = smooth((t - Double(s) * length) / 0.12)
        return (a.0 + (b.0 - a.0) * e, a.1 + (b.1 - a.1) * e)
    }

    // MARK: Turns

    /// Seconds into the current working turn, or nil between turns (first after 1.2–2.4 s, then every ~7.5 s).
    private static func workTurn(seed: UInt32, age: Double) -> Double? {
        let first = 1.2 + 1.2 * noise(seed, 41)
        guard age >= first else { return nil }
        let n = slot(age - first, 7.5)
        for k in [n, n - 1] where k >= 0 {
            let start = first + Double(k) * 7.5 + (k != 0 ? 1.5 * noise(seed, 60 &+ k) : 0)
            if age >= start && age < start + 1.5 { return age - start }
        }
        return nil
    }

    /// A celebration's sweep, radians: a small wind-up, a run, and a landing on nine whole turns.
    private static func celebration(_ t: Double) -> Double {
        let v = (9 * tau + 0.5) / 2.4625
        if t <= 0 { return 0 }
        if t < 0.24 { return -0.25 * (1 - cos(.pi * t / 0.24)) }
        if t < 0.54 { return -0.5 + v * (t - 0.24) * (t - 0.24) / 0.6 }
        if t < 2.54 { return -0.5 + v * (t - 0.39) }
        if t < 3.79 {
            let u = 1 - (t - 2.54) / 1.25
            return -0.5 + v * 2.15 + 1.25 * v * (1 - u * u * u * u) / 4
        }
        return 9 * tau
    }

    /// The nearest way round to an angle, −π…π.
    private static func near(_ a: Double) -> Double { a - tau * (a / tau).rounded() }

    // MARK: Poses

    private struct Context {
        let seed: UInt32
        let time: Double
        let t: Double
        let still: Bool
        let mood: AvatarMood

        var live: Double { still ? 0 : 1 }

        func wave(_ period: Double, _ phase: Double = 0) -> Double {
            still ? 0 : sin(AvatarMotion.tau * t / period + phase)
        }

        var base: AvatarPose {
            var p = AvatarPose()
            p.arc = mood == .happy ? 1 : 0
            return p
        }
    }

    /// The pose at one moment.
    /// - Parameters:
    ///   - time: animation clock, seconds.
    ///   - seed: per-avatar seed (see `hash`), so several avatars don't move in lockstep.
    ///   - stateAge: seconds since the state began; `done` celebrates and `working` turns from it.
    ///   - still: reduced motion / static render: a calm pose that holds still.
    static func pose(time: Double, state: AvatarState, mood: AvatarMood, seed: UInt32 = 0, stateAge: Double? = nil, still: Bool = false) -> AvatarPose {
        let t = still ? 0 : time + noise(seed, 7) * 10
        let ctx = Context(seed: seed, time: time, t: t, still: still, mood: mood)
        switch state {
        case .idle: return mood == .happy ? hop(ctx) : rest(ctx, pace: 1)
        case .working: return working(ctx, age: stateAge ?? max(0, time))
        case .waiting: return waiting(ctx)
        case .blocked:
            var p = ctx.base
            p.sy = 1.02; p.sx = 0.99; p.bang = 1
            return p
        case .done: return done(ctx, age: still ? doneTurn : (stateAge ?? doneTurn))
        }
    }

    /// The calm pose: breathing, sway, blinks and a wandering look.
    private static func rest(_ c: Context, pace: Double) -> AvatarPose {
        var p = c.base
        p.yaw += 0.07 * c.wave(6.1 * pace)
        p.pitch += 0.04 * c.wave(4.7 * pace, 1)
        p.roll = 1.6 * c.wave(5.3 * pace, 2)
        p.lift = c.still ? 0 : -0.45 * (1 - cos(tau * c.t / (3.4 * pace)))
        let breath = c.wave(3.4 * pace, -.pi / 2)
        p.sy = 1 + 0.012 * breath
        p.sx = 1 - 0.008 * breath
        if !c.still {
            p.blink = blink(seed: c.seed, t: c.t)
            (p.gazeX, p.gazeY) = wander(seed: c.seed, t: c.t)
        }
        return p
    }

    /// A happy bot with nothing to do hops every 0.92 s.
    private static func hop(_ c: Context) -> AvatarPose {
        var p = c.base
        let period = 0.92
        let u = c.still ? 0.5 : positiveMod(c.t, period) / period
        let air = 4 * u * (1 - u)
        let land = c.still ? 0 : clamp(1 - min(u, 1 - u) / 0.12, 0, 1)
        p.lift = c.still ? 0 : -3.2 * air
        p.sy = 1 - 0.09 * land + 0.03 * air * c.live
        p.sx = 1 + 0.07 * land - 0.015 * air * c.live
        p.roll = 4.5 * c.wave(period * 2)
        p.yaw += 0.1 * c.wave(period * 2, 0.6)
        return p
    }

    private static func working(_ c: Context, age: Double) -> AvatarPose {
        var p = c.base
        let beat = c.wave(0.7)
        p.yaw += 0.08 * c.wave(2.3, 0.4)
        p.pitch -= 0.05
        p.roll = 3 + 0.6 * beat
        p.lift = -0.3 * (0.5 + 0.5 * beat) * c.live
        p.sy = 0.99 - 0.008 * beat
        p.sx = 1.005 + 0.005 * beat
        p.squintL = 0.25
        p.squintR = 0.25
        if c.still {
            p.gazeX = 0.15
            p.gazeY = 0.3
            return p
        }
        (p.gazeX, p.gazeY) = dart(seed: c.seed, t: c.t)
        p.blink = blink(seed: c.seed, t: c.t * 1.3)
        if let into = workTurn(seed: c.seed, age: max(0, age)) {
            // A full circle easing in like a critically damped spring; the band rides it round.
            let e = 6.2 * into
            let turn = tau * (1 - (1 + e) * exp(-e))
            let swell = sin(turn / 2)
            p.ribbons = clamp(into / 0.16, 0, 1) * clamp((1.5 - into) / 0.5, 0, 1)
            p.sweep = turn
            p.yaw += 0.22 * swell
            p.roll += 3 * swell
            p.lift -= 1.2 * swell
            p.gazeX = clamp(p.gazeX * (1 - swell) - 0.85 * sin(turn), -1, 1)
            p.gazeY = p.gazeY * (1 - swell) - 0.3 * swell
        }
        return p
    }

    /// Leans to one side with slit eyes, glancing off; sighs every 6.5 s. Happy keeps its arcs.
    private static func waiting(_ c: Context) -> AvatarPose {
        var p = c.base
        let u = c.still ? 0 : positiveMod(c.t, 6.5) / 6.5
        let sigh = sin(tau * clamp(u / 0.33, 0, 1))
        p.yaw += 0.04 * c.wave(7.4)
        p.pitch += 0.02 + 0.03 * sigh
        p.roll = 7 + 1.2 * c.wave(6.4, 2)
        p.lift = -0.3 * (1 - cos(tau * c.t / 6.5)) * c.live
        p.sy = 1 + 0.025 * sigh
        p.sx = 1 - 0.012 * sigh
        p.gazeX = 0.5 + 0.15 * c.wave(8.2)
        p.gazeY = 0.1
        p.slit = 1 - p.arc
        if !c.still { p.blink = blink(seed: c.seed, t: c.t * 0.6) }
        return p
    }

    /// Celebrates: three body turns while the ribbons go round nine times, then rests (hopping
    /// when happy), and after a while again the other way round.
    private static func done(_ c: Context, age: Double) -> AvatarPose {
        let length = doneCycle * (1 + 0.15 * noise(c.seed, 31))
        let cycle = slot(max(0, age), length)
        let since = max(0, age) - Double(cycle) * length
        var p = rest(c, pace: 1.25)
        if c.mood == .happy && !c.still {
            // Ease into the hop after the turn and back out before the next one.
            let w = smooth((since - doneTurn) / 0.4) * smooth((length - since) / 0.4)
            if w > 0 { p = AvatarPose.blend(p, hop(c), w) }
        }
        if since < doneTurn {
            let swell = sin(.pi * since / doneTurn)
            let way: Double = cycle % 2 == 0 ? 1 : -1
            let sweep = celebration(since) * way
            p.yaw += near(sweep / 3)
            p.lift -= 2.2 * swell
            p.sy += 0.04 * swell
            p.ribbons = clamp(since / 0.1, 0, 1) * clamp((doneTurn - since) / 0.5, 0, 1)
            p.cage = 1
            p.sweep = way * max(0, celebration(since))
        }
        return p
    }

    // MARK: Marks

    /// The "!" alarm every 2.6 s: a jump (as a share of the mark unit) and a shake that dies away.
    static func bangAlarm(time: Double, seed: UInt32, still: Bool) -> (lift: Double, turn: Double) {
        if still { return (0, 0) }
        let t = time + noise(seed, 9) * 10
        let u = positiveMod(t, 2.6) / 2.6
        let alarm = u < 0.3 ? u / 0.3 : 1
        let jump = sin(.pi * alarm)
        let turn = 0.2 * sin(tau * 3 * alarm) * (1 - alarm)
        return (-0.09 * jump, turn)
    }

    /// How much of its size the body keeps while giving way to the mark, and how grown the mark is.
    static func markShares(_ bang: Double) -> (body: Double, mark: Double) {
        (1 - smooth(clamp(bang, 0, 1) / 0.55), smooth((clamp(bang, 0, 1) - 0.45) / 0.55))
    }
}
