import SwiftUI
import Synchronization

/// An avatar body parsed once: its SwiftUI path, tight bounds and a sampled outline,
/// all in the definition's 0…100 viewBox.
struct AvatarGeometry: Sendable {
    let path: Path
    let bounds: CGRect
    /// Points along every subpath (curves sampled), used to measure the body for the ribbons.
    let outline: [CGPoint]

    var center: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    /// How far the outline reaches from `center` along a direction (radians), either way.
    /// Points close to the line through the centre count; with none, the farthest projection wins.
    func reach(along angle: Double) -> Double {
        let ux = cos(angle), uy = sin(angle)
        let c = center
        let band = max(2.5, Double(min(bounds.width, bounds.height)) * 0.06)
        var near = 0.0, any = 0.0
        for p in outline {
            let dx = Double(p.x - c.x), dy = Double(p.y - c.y)
            let along = abs(dx * ux + dy * uy)
            any = max(any, along)
            if abs(dx * uy - dy * ux) < band { near = max(near, along) }
        }
        return near > 0 ? near : any
    }

    /// A plain circle, for an agent without an avatar definition.
    static let circle: AvatarGeometry = {
        var pts: [CGPoint] = []
        for k in 0..<48 {
            let a = Double(k) / 48 * 2 * .pi
            pts.append(CGPoint(x: 50 + 40 * cos(a), y: 50 + 40 * sin(a)))
        }
        return AvatarGeometry(
            path: Path(ellipseIn: CGRect(x: 10, y: 10, width: 80, height: 80)),
            bounds: CGRect(x: 10, y: 10, width: 80, height: 80),
            outline: pts
        )
    }()
}

/// SVG path data → SwiftUI `Path`. Supports M L H V C S Q T A Z in absolute and relative forms,
/// implicit repeated commands, packed arc flags and arcs (converted to cubic béziers).
/// Malformed input stops parsing at the first bad token and keeps what came before it.
enum AvatarSVG {
    private static let cache = Mutex<[String: AvatarGeometry]>([:])

    /// The parsed geometry for a path string, cached. An empty or unusable path yields the circle.
    static func geometry(for d: String) -> AvatarGeometry {
        if let hit = cache.withLock({ $0[d] }) { return hit }
        let parsed = parse(d)
        let geometry: AvatarGeometry
        if let bounds = boundsOf(parsed.outline), bounds.width > 0.5, bounds.height > 0.5 {
            geometry = AvatarGeometry(path: parsed.path, bounds: bounds, outline: parsed.outline)
        } else {
            geometry = .circle
        }
        cache.withLock { store in
            if store.count > 64 { store.removeAll() }
            store[d] = geometry
        }
        return geometry
    }

    /// Parse without caching: the path and a sampled outline.
    static func parse(_ d: String) -> (path: Path, outline: [CGPoint]) {
        var builder = PathBuilder()
        var scanner = TokenScanner(Array(d.utf8))
        var command: UInt8 = 0

        parsing: while true {
            if let next = scanner.command() {
                command = next
            } else if command == 0 || !scanner.atNumber() {
                break parsing // end of input or garbage
            }
            let relative = command >= 97 // lowercase
            let upper = relative ? command - 32 : command
            let ok: Bool
            switch upper {
            case 77: // M
                ok = builder.moveTo(&scanner, relative: relative)
                // Extra coordinate pairs after a move are line-tos.
                command = relative ? 108 : 76
            case 76: ok = builder.lineTo(&scanner, relative: relative)          // L
            case 72: ok = builder.horizontal(&scanner, relative: relative)      // H
            case 86: ok = builder.vertical(&scanner, relative: relative)        // V
            case 67: ok = builder.cubic(&scanner, relative: relative, smooth: false) // C
            case 83: ok = builder.cubic(&scanner, relative: relative, smooth: true)  // S
            case 81: ok = builder.quad(&scanner, relative: relative, smooth: false)  // Q
            case 84: ok = builder.quad(&scanner, relative: relative, smooth: true)   // T
            case 65: ok = builder.arc(&scanner, relative: relative)             // A
            case 90: // Z
                builder.close()
                command = 0 // numbers may not follow Z without a new command
                ok = true
            default:
                ok = false
            }
            if !ok { break parsing }
        }
        return (builder.path, builder.outline)
    }

    private static func boundsOf(_ pts: [CGPoint]) -> CGRect? {
        guard var minX = pts.first?.x else { return nil }
        var maxX = minX, minY = pts[0].y, maxY = minY
        for p in pts {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

// MARK: - Tokens

private struct TokenScanner {
    let bytes: [UInt8]
    var index = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    private static func isSeparator(_ c: UInt8) -> Bool {
        c == 32 || c == 44 || c == 9 || c == 10 || c == 13 || c == 12
    }

    private static func isDigit(_ c: UInt8) -> Bool { c >= 48 && c <= 57 }

    mutating func skip() {
        while index < bytes.count, Self.isSeparator(bytes[index]) { index += 1 }
    }

    /// The next command letter, if the next token is one.
    mutating func command() -> UInt8? {
        skip()
        guard index < bytes.count else { return nil }
        switch bytes[index] {
        case 77, 109, 76, 108, 72, 104, 86, 118, 67, 99, 83, 115, 81, 113, 84, 116, 65, 97, 90, 122:
            defer { index += 1 }
            return bytes[index]
        default:
            return nil
        }
    }

    mutating func atNumber() -> Bool {
        skip()
        guard index < bytes.count else { return false }
        let c = bytes[index]
        return Self.isDigit(c) || c == 46 || c == 45 || c == 43
    }

    mutating func number() -> Double? {
        skip()
        let start = index
        if index < bytes.count, bytes[index] == 45 || bytes[index] == 43 { index += 1 }
        var digits = 0
        while index < bytes.count, Self.isDigit(bytes[index]) { index += 1; digits += 1 }
        if index < bytes.count, bytes[index] == 46 {
            index += 1
            while index < bytes.count, Self.isDigit(bytes[index]) { index += 1; digits += 1 }
        }
        guard digits > 0 else { index = start; return nil }
        if index < bytes.count, bytes[index] == 101 || bytes[index] == 69 { // e / E
            var probe = index + 1
            if probe < bytes.count, bytes[probe] == 45 || bytes[probe] == 43 { probe += 1 }
            if probe < bytes.count, Self.isDigit(bytes[probe]) {
                index = probe
                while index < bytes.count, Self.isDigit(bytes[index]) { index += 1 }
            }
        }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        guard let value = Double(text), value.isFinite else { index = start; return nil }
        return value
    }

    /// An arc flag: a single 0 or 1, which may be packed against the next number.
    mutating func flag() -> Bool? {
        skip()
        guard index < bytes.count else { return nil }
        switch bytes[index] {
        case 48: index += 1; return false
        case 49: index += 1; return true
        default: return nil
        }
    }
}

// MARK: - Building

private struct PathBuilder {
    var path = Path()
    var outline: [CGPoint] = []
    var current = CGPoint.zero
    var start = CGPoint.zero
    var needsMove = true
    var lastCubic: CGPoint?
    var lastQuad: CGPoint?

    private mutating func point(_ s: inout TokenScanner, relative: Bool) -> CGPoint? {
        guard let x = s.number(), let y = s.number() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }

    private mutating func beginIfNeeded() {
        if needsMove {
            path.move(to: current)
            start = current
            needsMove = false
        }
    }

    mutating func moveTo(_ s: inout TokenScanner, relative: Bool) -> Bool {
        guard let p = point(&s, relative: relative) else { return false }
        path.move(to: p)
        current = p; start = p; needsMove = false
        lastCubic = nil; lastQuad = nil
        outline.append(p)
        return true
    }

    private mutating func line(to p: CGPoint) {
        beginIfNeeded()
        path.addLine(to: p)
        current = p
        lastCubic = nil; lastQuad = nil
        outline.append(p)
    }

    mutating func lineTo(_ s: inout TokenScanner, relative: Bool) -> Bool {
        guard let p = point(&s, relative: relative) else { return false }
        line(to: p)
        return true
    }

    mutating func horizontal(_ s: inout TokenScanner, relative: Bool) -> Bool {
        guard let x = s.number() else { return false }
        line(to: CGPoint(x: relative ? current.x + x : x, y: current.y))
        return true
    }

    mutating func vertical(_ s: inout TokenScanner, relative: Bool) -> Bool {
        guard let y = s.number() else { return false }
        line(to: CGPoint(x: current.x, y: relative ? current.y + y : y))
        return true
    }

    mutating func cubic(_ s: inout TokenScanner, relative: Bool, smooth: Bool) -> Bool {
        let c1: CGPoint
        if smooth {
            // Reflect the previous control point only after C or S.
            if let last = lastCubic { c1 = CGPoint(x: 2 * current.x - last.x, y: 2 * current.y - last.y) } else { c1 = current }
        } else {
            guard let p = point(&s, relative: relative) else { return false }
            c1 = p
        }
        guard let c2 = point(&s, relative: relative), let end = point(&s, relative: relative) else { return false }
        addCubic(c1, c2, end)
        lastCubic = c2
        return true
    }

    mutating func quad(_ s: inout TokenScanner, relative: Bool, smooth: Bool) -> Bool {
        let c: CGPoint
        if smooth {
            if let last = lastQuad { c = CGPoint(x: 2 * current.x - last.x, y: 2 * current.y - last.y) } else { c = current }
        } else {
            guard let p = point(&s, relative: relative) else { return false }
            c = p
        }
        guard let end = point(&s, relative: relative) else { return false }
        beginIfNeeded()
        let p0 = current
        path.addQuadCurve(to: end, control: c)
        for k in 1...8 {
            let t = CGFloat(k) / 8, m = 1 - t
            outline.append(CGPoint(x: m * m * p0.x + 2 * m * t * c.x + t * t * end.x,
                                   y: m * m * p0.y + 2 * m * t * c.y + t * t * end.y))
        }
        current = end
        lastCubic = nil
        lastQuad = c
        return true
    }

    private mutating func addCubic(_ c1: CGPoint, _ c2: CGPoint, _ end: CGPoint) {
        beginIfNeeded()
        let p0 = current
        path.addCurve(to: end, control1: c1, control2: c2)
        for k in 1...8 {
            let t = CGFloat(k) / 8, m = 1 - t
            let a = m * m * m, b = 3 * m * m * t, c = 3 * m * t * t, d = t * t * t
            outline.append(CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * end.x,
                                   y: a * p0.y + b * c1.y + c * c2.y + d * end.y))
        }
        current = end
        lastQuad = nil
    }

    mutating func arc(_ s: inout TokenScanner, relative: Bool) -> Bool {
        guard let rxIn = s.number(), let ryIn = s.number(), let rotation = s.number(),
              let large = s.flag(), let sweep = s.flag(),
              let end = point(&s, relative: relative) else { return false }
        appendArc(rx: abs(rxIn), ry: abs(ryIn), degrees: rotation, large: large, sweep: sweep, to: end)
        lastCubic = nil; lastQuad = nil
        return true
    }

    /// Endpoint-parameterized elliptical arc as cubic béziers of at most a quarter turn each.
    private mutating func appendArc(rx rxIn: Double, ry ryIn: Double, degrees: Double, large: Bool, sweep: Bool, to end: CGPoint) {
        let p0 = current
        if p0 == end { return }
        if rxIn < 1e-9 || ryIn < 1e-9 { line(to: end); return }
        var rx = rxIn, ry = ryIn
        let phi = degrees * .pi / 180, cp = cos(phi), sp = sin(phi)
        let dx2 = Double(p0.x - end.x) / 2, dy2 = Double(p0.y - end.y) / 2
        let x1 = cp * dx2 + sp * dy2, y1 = -sp * dx2 + cp * dy2
        // Radii too small to span the endpoints scale up until they do.
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { let k = lambda.squareRoot(); rx *= k; ry *= k }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let coef = (large != sweep ? 1.0 : -1.0) * (den > 0 ? max(0, num / den).squareRoot() : 0)
        let cxp = coef * rx * y1 / ry, cyp = -coef * ry * x1 / rx
        let cx = cp * cxp - sp * cyp + Double(p0.x + end.x) / 2
        let cy = sp * cxp + cp * cyp + Double(p0.y + end.y) / 2
        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let theta1 = angle(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry)
        var delta = angle((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(segments)
        let t = 4.0 / 3.0 * tan(step / 4)
        func map(_ ux: Double, _ uy: Double) -> CGPoint {
            CGPoint(x: cx + rx * ux * cp - ry * uy * sp, y: cy + rx * ux * sp + ry * uy * cp)
        }
        for i in 0..<segments {
            let a1 = theta1 + Double(i) * step, a2 = a1 + step
            let c1 = map(cos(a1) - t * sin(a1), sin(a1) + t * cos(a1))
            let c2 = map(cos(a2) + t * sin(a2), sin(a2) - t * cos(a2))
            let e = i == segments - 1 ? end : map(cos(a2), sin(a2))
            addCubic(c1, c2, e)
        }
    }

    mutating func close() {
        if !needsMove { path.closeSubpath() }
        current = start
        needsMove = true
        lastCubic = nil; lastQuad = nil
    }
}
