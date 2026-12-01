import SwiftUI

/// Where one eye is drawn this frame, in viewBox units.
struct AvatarEyeSpot: Sendable {
    /// Centre, gaze included.
    var x: Double
    var y: Double
    /// Neutral size.
    var w: Double
    var h: Double
    /// Pill height after blink and squint, and how far that moves it down.
    var open: Double
    var shift: Double
}

/// The eyes, ported from open-bot-avatar's eyes.ts: the plain pill, the happy arc and the
/// waiting slit are each walked as a closed outline at even steps, so mixing them point by point
/// morphs one into another instead of swapping shapes.
enum AvatarEyes {
    static let width = 4.0
    static let height = 11.0
    private static let gazeX = 1.5
    private static let gazeY = 1.1
    private static let steps = 40
    private static let arcShape = (halfWidth: 0.72, base: 0.1, peak: 0.42, stroke: 0.6)
    private static let slitShape = (length: 1.9, thick: 0.5, tip: 0.2)

    static func spots(_ eyes: AvatarDefinition.Eyes, pose: AvatarPose) -> [AvatarEyeSpot] {
        let s = max(0.2, eyes.scale)
        let w = width * s, h = height * s
        let dx = pose.gazeX * gazeX * s
        let dy = pose.gazeY * gazeY * s
        return [0, 1].map { i in
            let squint = i == 0 ? pose.squintL : pose.squintR
            let open = max(h * max(0.09, (1 - pose.blink) * (1 - squint * 0.4)), w * 0.55)
            let cx = eyes.x + (i == 0 ? -eyes.spacing / 2 : eyes.spacing / 2)
            return AvatarEyeSpot(x: cx + dx, y: eyes.y + dy, w: w, h: h, open: open, shift: (h - open) * 0.18)
        }
    }

    /// The outline of one eye as a smooth closed path.
    static func path(arc arcWeight: Double, slit slitWeight: Double, spot e: AvatarEyeSpot) -> Path {
        let a = min(1, max(0, arcWeight))
        let s = min(1 - a, max(0, slitWeight))
        if a <= 0.001 && s <= 0.001 {
            let rect = CGRect(x: e.x - e.w / 2, y: e.y + e.shift - e.open / 2, width: e.w, height: e.open)
            return Path(roundedRect: rect, cornerRadius: min(e.w, e.open) / 2)
        }
        let shapes: [(Double, [CGPoint])] = [
            (1 - a - s, pill(e.x, e.y + e.shift, e.w, e.open)),
            (a, arc(e)),
            (s, slit(e)),
        ]
        var out = [CGPoint](repeating: .zero, count: steps)
        for (weight, shape) in shapes where weight > 0.0005 {
            let pts = resample(shape, steps)
            for i in 0..<steps {
                out[i].x += pts[i].x * weight
                out[i].y += pts[i].y * weight
            }
        }
        return smoothPath(out)
    }

    // MARK: Outlines (closed, from the top centre, clockwise)

    private static func sweep(_ cx: Double, _ cy: Double, _ r: Double, _ from: Double, _ to: Double, _ n: Int) -> [CGPoint] {
        (0...n).map { i in
            let ang = from + (to - from) * Double(i) / Double(n)
            return CGPoint(x: cx + cos(ang) * r, y: cy + sin(ang) * r)
        }
    }

    private static func pill(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double) -> [CGPoint] {
        let r = min(w, h) / 2
        let fx = w / 2 - r, fy = h / 2 - r
        let q = Double.pi / 2
        return [CGPoint(x: cx, y: cy - h / 2)]
            + sweep(cx + fx, cy - fy, r, -q, 0, 6)
            + sweep(cx + fx, cy + fy, r, 0, q, 6)
            + sweep(cx - fx, cy + fy, r, q, 2 * q, 6)
            + sweep(cx - fx, cy - fy, r, 2 * q, 3 * q, 6)
    }

    private static func arc(_ e: AvatarEyeSpot) -> [CGPoint] {
        let hw = e.w * arcShape.halfWidth
        let base = e.y + e.h * arcShape.base, peak = e.y - e.h * arcShape.peak
        let r = e.w * arcShape.stroke / 2
        func at(_ s: Double) -> (p: CGPoint, n: CGPoint) {
            let m = 1 - s
            let x = e.x + hw * (2 * s - 1), y = (m * m + s * s) * base + 2 * m * s * peak
            let tx = 2 * hw, ty = 2 * (2 * s - 1) * (base - peak)
            let len = max(1e-9, (tx * tx + ty * ty).squareRoot())
            return (CGPoint(x: x, y: y), CGPoint(x: ty / len, y: -tx / len))
        }
        func edge(_ from: Double, _ to: Double, _ side: Double) -> [CGPoint] {
            (0...8).map { i in
                let (p, n) = at(from + (to - from) * Double(i) / 8)
                return CGPoint(x: p.x + n.x * r * side, y: p.y + n.y * r * side)
            }
        }
        func end(_ s: Double) -> [CGPoint] {
            let (p, n) = at(s)
            let up = atan2(Double(n.y), Double(n.x))
            return s == 1
                ? sweep(p.x, p.y, r, up, up + .pi, 8)
                : sweep(p.x, p.y, r, up + .pi, up + 2 * .pi, 8)
        }
        return edge(0.5, 1, 1) + end(1) + edge(1, 0, -1) + end(0) + edge(0, 0.5, 1)
    }

    private static func slit(_ e: AvatarEyeSpot) -> [CGPoint] {
        let length = e.w * slitShape.length
        let thick = e.w * slitShape.thick * min(1, max(0.3, e.open / e.h))
        let c = cos(slitShape.tip), s = sin(slitShape.tip)
        return pill(0, 0, length, thick).map { p in
            CGPoint(x: e.x + p.x * c - p.y * s, y: e.y + p.x * s + p.y * c)
        }
    }

    /// `count` points at even steps along a closed polyline, the first at its first point.
    private static func resample(_ pts: [CGPoint], _ count: Int) -> [CGPoint] {
        let n = pts.count
        guard n > 1 else { return [CGPoint](repeating: pts.first ?? .zero, count: count) }
        var at: [Double] = [0]
        at.reserveCapacity(n + 1)
        for i in 0..<n {
            let a = pts[i], b = pts[(i + 1) % n]
            at.append(at[i] + hypot(Double(b.x - a.x), Double(b.y - a.y)))
        }
        let total = at[n]
        var out: [CGPoint] = []
        out.reserveCapacity(count)
        var i = 0
        for k in 0..<count {
            let s = Double(k) / Double(count) * total
            while i < n - 1 && at[i + 1] < s { i += 1 }
            let a = pts[i], b = pts[(i + 1) % n]
            let u = at[i + 1] > at[i] ? (s - at[i]) / (at[i + 1] - at[i]) : 0
            out.append(CGPoint(x: Double(a.x) + Double(b.x - a.x) * u, y: Double(a.y) + Double(b.y - a.y) * u))
        }
        return out
    }

    /// A smooth closed path through an outline: one quadratic per point, joined at the midpoints.
    private static func smoothPath(_ pts: [CGPoint]) -> Path {
        let n = pts.count
        var path = Path()
        guard n > 2 else { return path }
        func mid(_ i: Int) -> CGPoint {
            let a = pts[i % n], b = pts[(i + 1) % n]
            return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
        path.move(to: mid(n - 1))
        for i in 0..<n {
            path.addQuadCurve(to: mid(i), control: pts[i])
        }
        path.closeSubpath()
        return path
    }
}
