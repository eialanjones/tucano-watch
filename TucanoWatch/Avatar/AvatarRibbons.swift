import SwiftUI

/// One piece of a ribbon: the part in front of the body or the part behind it, as a filled outline.
struct AvatarRibbonPiece: Sendable {
    var points: [CGPoint]
    var front: Bool
    /// Which ribbon (index into the palette's runs).
    var ribbon: Int
    /// The stretch of the ribbon this piece covers, 0 (tail) … 1 (head), and the ribbon's centre
    /// at either end of it, for a gradient along the ribbon.
    var alongFrom: Double
    var alongTo: Double
    var from: CGPoint
    var to: CGPoint
}

/// The ribbons that sweep round a working or celebrating bot, ported from open-bot-avatar's
/// effects.ts. A hoop is a ring tipped out of the screen (a flat ellipse) and rolled a little; its
/// near side is the top, so a ribbon crosses in front of the body along the top and behind it
/// along the bottom. Working: one hoop with 3–5 ribbons. Done: three hoops of three, a cage.
enum AvatarRibbons {
    private static let unit = 80.0 / 228.541
    private static let ringDefault = 38.8 * (116 / 114.2705)
    private static let rimMargin = 2.0
    private static let hoopTilt = 0.386
    private static let hoopRoll = 0.157
    private static let hoopJitter = 0.24
    private static let tiltJitter = 0.08
    private static let ladder = 38.0
    private static let arcRange = (2.2, 3.4)
    private static let follow = (0.74, 0.94)
    private static let drift = (0.5, 1.1)
    private static let widen = 2.5
    private static let startLag = 0.18
    private static let sizeFew = (8.0, 10.5)
    private static let sizeFour = (6.6, 8.6)
    private static let sizeMany = (5.6, 7.4)
    private static let brush = 1.7 * 1.98
    private static let far = 0.72
    private static let growS = 0.34
    private static let stagger = (0.055, 0.105)
    private static let sweepRate = (6.3, 15.0)
    private static let hoops = 3
    private static let lanesPerHoop = 3
    private static let samples = 24
    private static let stretch = 6
    private static let sliver = 0.02
    private static let capPoints = 7

    private static func mix(_ r: (Double, Double), _ u: Double) -> Double { r.0 + (r.1 - r.0) * u }

    /// How each hoop is rolled in the picture; hoop 0 is a working turn's.
    static func hoopRolls(seed: UInt32) -> [Double] {
        (0..<hoops).map { i in
            hoopRoll + Double(i) * .pi / Double(hoops) + (AvatarMotion.noise(seed, 450 + i) - 0.5) * hoopJitter
        }
    }

    /// The ribbon pieces at one moment.
    /// - Parameters:
    ///   - center: the hoops' centre (follows the body's hop and squash, not its lean).
    ///   - reach: how far the body reaches from the centre along a direction (radians).
    static func pieces(center: CGPoint, reach: (Double) -> Double, presence: Double, seed: UInt32, sweep: Double, cage: Double) -> [AvatarRibbonPiece] {
        let k = AvatarMotion.clamp(presence, 0, 1)
        guard k > 0.01 else { return [] }
        let more = cage >= 0.5
        let rolls = hoopRolls(seed: seed)
        let cageRing = more ? (rolls.map(reach).max() ?? ringDefault) + rimMargin : ringDefault
        let dir: Double = sweep < 0 ? -1 : 1
        let total = abs(sweep)
        let since = total / (more ? sweepRate.1 : sweepRate.0)
        let cx = Double(center.x), cy = Double(center.y)
        var pieces: [AvatarRibbonPiece] = []

        for i in 0..<(more ? hoops : 1) {
            let roll = rolls[i]
            let tilt = hoopTilt + (AvatarMotion.noise(seed, 460 + i) - 0.5) * tiltJitter
            let ring = more ? cageRing : reach(roll) + rimMargin
            let lanes = (i > 0 || more) ? lanesPerHoop : Int((3 + 2 * AvatarMotion.noise(seed, 47)).rounded())
            let flat = sin(tilt), depth = cos(tilt)
            let cr = cos(roll), sr = sin(roll)

            for l in 0..<lanes {
                func n(_ m: Int) -> Double { AvatarMotion.noise(seed, 500 + (i * lanesPerHoop + l) * 11 + m) }
                let order = more ? l * hoops + i : l
                let at = Double(order) * mix(stagger, n(7))
                let life = since - at
                if life <= 0 { continue }
                let before = since > 0 ? total * (at / since) : 0
                let r = ring + Double(l) * ladder * unit / Double(max(1, lanes - 1)) + mix((0, widen), n(2)) * unit * life
                let travel = (total - before) * mix(follow, n(3)) + mix(drift, n(4)) * life
                let head = dir * (before + travel - startLag * n(5))
                let ret = 1 - AvatarMotion.clamp(k * 1.25, 0, 1)
                let length = min(mix(arcRange, n(6)), travel) * (1 - ret * ret * (3 - 2 * ret))
                if length <= 0.02 { continue }
                let sizeRange = more ? sizeMany : (lanes <= 3 ? sizeFew : (lanes == 4 ? sizeFour : sizeMany))
                let size = mix(sizeRange, n(8))
                let nearHead = AvatarMotion.clamp(cos(head) * depth, 0, 1)
                var full = size * brush * unit * (far + (1 - far) * nearHead) * AvatarMotion.smooth(life / growS) * (1 - 0.72 * ret * ret)

                func lam(_ u: Double) -> Double { head - dir * length * (1 - u) }
                // Sample evenly, plus exactly where the ribbon changes layer (the hoop's sides).
                var ss = (0...samples).map { Double($0) / Double(samples) }
                let lo = min(head, head - dir * length), hi = max(head, head - dir * length)
                var side = Int(((lo - .pi / 2) / .pi).rounded(.up))
                while .pi / 2 + Double(side) * .pi < hi {
                    let u = 1 - (head - (.pi / 2 + Double(side) * .pi)) / (dir * length)
                    let d = sliver / length
                    for o in [-d, 0, d] where u + o > 0 && u + o < 1 { ss.append(u + o) }
                    side += 1
                }
                ss.sort()
                let near = ss.map { cos(lam($0) + dir * 1e-6) > 0 }

                var mid: [CGPoint] = [], halfs: [Double] = [], norm: [CGPoint] = [], bend: [Double] = []
                mid.reserveCapacity(ss.count)
                for u in ss {
                    let a = lam(u)
                    let sn = sin(a), c = cos(a)
                    let nx = sn * flat, ny = -c
                    let nl = max(1e-9, (nx * nx + ny * ny).squareRoot())
                    let ux = nx / nl, uy = ny / nl
                    let y = ny * flat
                    mid.append(CGPoint(x: cx + r * (sn * cr - y * sr), y: cy + r * (sn * sr + y * cr)))
                    norm.append(CGPoint(x: ux * cr - uy * sr, y: ux * sr + uy * cr))
                    halfs.append(0.5 + 0.5 * u)
                    bend.append(r * pow(c * c + flat * flat * sn * sn, 1.5) / flat)
                }
                let last = ss.count - 1
                guard last >= 1 else { continue }
                var onScreen = 0.0
                for j in 1...last { onScreen += hypot(Double(mid[j].x - mid[j - 1].x), Double(mid[j].y - mid[j - 1].y)) }
                full = min(full, 0.34 * onScreen)
                for j in 0...last { halfs[j] = min(halfs[j] * full / 2, 0.9 * bend[j]) }

                func edge(_ j: Int, _ sign: Double) -> CGPoint {
                    CGPoint(x: Double(mid[j].x) + sign * Double(norm[j].x) * halfs[j],
                            y: Double(mid[j].y) + sign * Double(norm[j].y) * halfs[j])
                }
                func cap(_ j: Int, ahead: Bool) -> [CGPoint] {
                    let o = ahead ? mid[j - 1] : mid[j + 1]
                    var tx = Double(ahead ? mid[j].x - o.x : o.x - mid[j].x)
                    var ty = Double(ahead ? mid[j].y - o.y : o.y - mid[j].y)
                    let tl = max(1e-9, (tx * tx + ty * ty).squareRoot())
                    tx /= tl; ty /= tl
                    let nx = Double(norm[j].x), ny = Double(norm[j].y), h = halfs[j]
                    return (1..<capPoints).map { c in
                        let t = Double.pi * Double(c) / Double(capPoints)
                        let e = ahead ? cos(t) : -cos(t), g = ahead ? sin(t) : -sin(t)
                        return CGPoint(x: Double(mid[j].x) + (nx * e + tx * g) * h, y: Double(mid[j].y) + (ny * e + ty * g) * h)
                    }
                }

                // Runs on one side, at most a stretch long, become pieces that overlap where they meet.
                var from = 0
                for j in 1...last {
                    let turns = j < last && near[j] != near[from]
                    if j < last && !turns && j - from < stretch { continue }
                    let to = j
                    let behind = !near[from]
                    let end = to < last && (!turns || behind) ? to + 1 : to
                    let start = from > 0 && behind && near[from - 1] ? from - 1 : from
                    var pts: [CGPoint] = []
                    pts.reserveCapacity((end - start + 1) * 2 + capPoints * 2)
                    for q in start...end { pts.append(edge(q, 1)) }
                    if end == last { pts.append(contentsOf: cap(last, ahead: true)) }
                    for q in stride(from: end, through: start, by: -1) { pts.append(edge(q, -1)) }
                    if start == 0 { pts.append(contentsOf: cap(0, ahead: false)) }
                    pieces.append(AvatarRibbonPiece(
                        points: pts, front: near[from], ribbon: i * lanesPerHoop + l,
                        alongFrom: ss[from], alongTo: ss[to], from: mid[from], to: mid[to]
                    ))
                    from = j
                }
            }
        }
        return pieces
    }
}
