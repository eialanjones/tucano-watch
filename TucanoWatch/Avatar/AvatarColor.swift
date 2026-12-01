import SwiftUI

/// An sRGB color as plain numbers (0…1), for the color math the avatar needs per frame.
struct AvatarRGB: Sendable, Hashable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r; self.g = g; self.b = b
    }

    init(_ color: Color, in environment: EnvironmentValues) {
        let resolved = color.resolve(in: environment)
        r = Double(resolved.red); g = Double(resolved.green); b = Double(resolved.blue)
    }

    var color: Color { Color(red: clamp01(r), green: clamp01(g), blue: clamp01(b)) }

    func opacity(_ a: Double) -> Color { color.opacity(a) }

    func mix(_ o: AvatarRGB, _ t: Double) -> AvatarRGB {
        AvatarRGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }

    /// Toward white.
    func lighter(_ t: Double) -> AvatarRGB { mix(AvatarRGB(r: 1, g: 1, b: 1), t) }

    /// Darker while keeping the hue rich (the original's `shade`): toward a deeper, slightly
    /// more saturated version of the color rather than toward gray-black.
    func deeper(_ t: Double) -> AvatarRGB {
        let m = max(r, g, b)
        let deep = AvatarRGB(r: r * 0.35 - (m - r) * 0.1, g: g * 0.35 - (m - g) * 0.1, b: b * 0.35 - (m - b) * 0.1)
        return mix(deep, t)
    }

    /// A brighter, warmer glow version for rims and light passing through the glass.
    func glow(_ t: Double) -> AvatarRGB {
        let m = max(r, g, b, 0.001)
        let vivid = AvatarRGB(r: r / m, g: g / m, b: b / m)
        return mix(vivid.lighter(0.35), t)
    }

    static let ink = AvatarRGB(r: 0x15 / 255.0, g: 0x15 / 255.0, b: 0x15 / 255.0)
    static let tucano = AvatarRGB(r: 1, g: 138 / 255.0, b: 61 / 255.0)
}

private func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

/// OKLCH conversions and the ribbon palette, ported from open-bot-avatar (color.ts, render.ts).
enum AvatarPalette {
    private static func toLinear(_ v: Double) -> Double {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    private static func fromLinear(_ v: Double) -> Double {
        v <= 0.0031308 ? 12.92 * v : 1.055 * pow(max(0, v), 1 / 2.4) - 0.055
    }

    static func oklch(of c: AvatarRGB) -> (l: Double, c: Double, h: Double) {
        let r = toLinear(clamp01(c.r)), g = toLinear(clamp01(c.g)), b = toLinear(clamp01(c.b))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
        let A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        let B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        var h = atan2(B, A) * 180 / .pi
        if h < 0 { h += 360 }
        return (L, (A * A + B * B).squareRoot(), h)
    }

    private static func oklchLinear(_ L: Double, _ C: Double, _ h: Double) -> (Double, Double, Double) {
        let a = C * cos(h * .pi / 180), b = C * sin(h * .pi / 180)
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(L - 0.0894841775 * a - 1.291485548 * b, 3)
        return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s)
    }

    /// An OKLCH color in sRGB, chroma lowered until it fits the gamut.
    static func rgb(l: Double, c: Double, h: Double) -> AvatarRGB {
        func fits(_ chroma: Double) -> Bool {
            let v = oklchLinear(l, chroma, h)
            return [v.0, v.1, v.2].allSatisfy { $0 >= -1e-4 && $0 <= 1 + 1e-4 }
        }
        var lo = 0.0, hi = c
        if !fits(hi) {
            for _ in 0..<14 {
                let mid = (lo + hi) / 2
                if fits(mid) { lo = mid } else { hi = mid }
            }
            hi = lo
        }
        let v = oklchLinear(l, hi, h)
        return AvatarRGB(r: fromLinear(v.0), g: fromLinear(v.1), b: fromLinear(v.2))
    }

    private static func turn(_ h: Double, toward to: Double, by: Double) -> Double {
        var d = (to - h + 540).truncatingRemainder(dividingBy: 360) - 180
        if d.isNaN { d = 0 }
        let step = d < 0 ? -min(-d, by) : min(d, by)
        return (h + step + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Nine color runs (tail → head, five stops each): band by band, three lanes per band.
    /// Steps along the body's own ramp, lighter and warmer or darker and cooler.
    static func ribbonRuns(for color: AvatarRGB, seed: UInt32) -> [[AvatarRGB]] {
        let rampLight = 0.09, rampHue = 14.0, range = (0.36, 0.9), warm = 100.0
        let (light, chroma, hue) = oklch(of: color)
        let neutral = chroma < 0.04
        let base = neutral ? (130 + AvatarMotion.noise(seed, 500) * 310).truncatingRemainder(dividingBy: 360) : hue
        let c = neutral ? 0.025 : max(chroma, 0.17)
        let from = min(range.1, max(range.0, light))
        var steps: [Int] = []
        var k = 1
        while steps.count < 5 && k < 10 {
            for step in [k, -k] {
                let l = from + Double(step) * rampLight
                if steps.count < 5 && l >= range.0 - 1e-9 && l <= range.1 + 1e-9 { steps.append(step) }
            }
            k += 1
        }
        while steps.count < 5 { steps.append(steps.last ?? 1) }
        let shades: [(step: Int, run: [AvatarRGB])] = steps.map { step in
            let l = from + Double(step) * rampLight
            let h = turn(base, toward: step > 0 ? warm : warm + 180, by: rampHue * Double(abs(step)))
            let away: Double = step > 0 ? 1 : -1
            let run = (0..<5).map { n -> AvatarRGB in
                let t = Double(n) / 4
                let hh = turn(h, toward: away > 0 ? warm : warm + 180, by: 25 * t)
                return rgb(l: min(0.9, max(0.26, l + away * 0.13 * t)), c: c, h: hh)
            }
            return (step, run)
        }
        let bands = [[0, 1, 2], [2, 0, 3], [1, 2, 0]]
        return bands.flatMap { pick in
            pick.map { shades[$0] }.sorted { $0.step > $1.step }.map { $0.run }
        }
    }

    /// The color `t` (0…1) of the way along a run.
    static func at(_ run: [AvatarRGB], _ t: Double) -> AvatarRGB {
        guard run.count > 1 else { return run.first ?? .tucano }
        let x = min(1, max(0, t)) * Double(run.count - 1)
        let n = min(Int(x), run.count - 2)
        return run[n].mix(run[n + 1], x - Double(n))
    }
}
