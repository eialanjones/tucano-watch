import SwiftUI

/// Colours of the forest background for one moment of the day. Palettes are kept as RGB triples so
/// interpolating between the hour keys is exact; `Color`s are only built from the final result.
struct ForestPalette: Sendable {
    let sky1: Color
    let sky2: Color
    let far: Color
    let mid: Color
    let near: Color
    let rib: Color
    /// The glow behind the toucan, already at its own opacity.
    let halo: Color
    /// 0…1 visibility of the stars and the fireflies.
    let stars: Double
    let flies: Double

    /// Raw palette: RGB in 0…1 plus the scalar fields, used for interpolation.
    private struct Raw: Sendable {
        var sky1, sky2, far, mid, near, rib, halo: SIMD3<Double>
        var haloA, stars, flies: Double

        init(_ sky1: UInt32, _ sky2: UInt32, _ far: UInt32, _ mid: UInt32, _ near: UInt32, _ rib: UInt32,
             _ halo: UInt32, haloA: Double, stars: Double, flies: Double) {
            func rgb(_ v: UInt32) -> SIMD3<Double> {
                SIMD3(Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
            }
            self.sky1 = rgb(sky1); self.sky2 = rgb(sky2); self.far = rgb(far); self.mid = rgb(mid)
            self.near = rgb(near); self.rib = rgb(rib); self.halo = rgb(halo)
            self.haloA = haloA; self.stars = stars; self.flies = flies
        }

        static func mix(_ a: Raw, _ b: Raw, _ k: Double) -> Raw {
            var o = a
            o.sky1 = a.sky1 + (b.sky1 - a.sky1) * k
            o.sky2 = a.sky2 + (b.sky2 - a.sky2) * k
            o.far = a.far + (b.far - a.far) * k
            o.mid = a.mid + (b.mid - a.mid) * k
            o.near = a.near + (b.near - a.near) * k
            o.rib = a.rib + (b.rib - a.rib) * k
            o.halo = a.halo + (b.halo - a.halo) * k
            o.haloA = a.haloA + (b.haloA - a.haloA) * k
            o.stars = a.stars + (b.stars - a.stars) * k
            o.flies = a.flies + (b.flies - a.flies) * k
            return o
        }
    }

    private static let night = Raw(0x04060d, 0x16264a, 0x132a40, 0x0b1828, 0x04090f, 0x1d3350, 0xa9bcff, haloA: 0.22, stars: 1, flies: 1)
    private static let dawn = Raw(0x1d1c47, 0xe9907a, 0x4d4569, 0x2a2742, 0x0e0d19, 0x3c3858, 0xffcfae, haloA: 0.3, stars: 0.25, flies: 0)
    private static let day = Raw(0x0a3a4d, 0x3d998a, 0x2c7b59, 0x1a573d, 0x0a291c, 0x2a6e4e, 0xfff4d8, haloA: 0.28, stars: 0, flies: 0)
    private static let dusk = Raw(0x2a1240, 0xe3672c, 0x5c2a2b, 0x2f1515, 0x0d0606, 0x4a2222, 0xffb072, haloA: 0.36, stars: 0.1, flies: 0.3)
    private static let aod = Raw(0x000000, 0x000000, 0x0b0b0c, 0x070708, 0x040405, 0x111114, 0x000000, haloA: 0, stars: 0, flies: 0)

    /// Hour (0…24) → palette; colours are interpolated between these keys.
    private static let keys: [(hour: Double, raw: Raw)] = [
        (0, night), (5, night), (6.6, dawn), (9, day), (16, day), (18.4, dusk), (20.4, night), (24, night),
    ]

    private init(_ r: Raw) {
        func color(_ v: SIMD3<Double>) -> Color { Color(.sRGB, red: v.x, green: v.y, blue: v.z, opacity: 1) }
        sky1 = color(r.sky1); sky2 = color(r.sky2); far = color(r.far); mid = color(r.mid)
        near = color(r.near); rib = color(r.rib)
        halo = Color(.sRGB, red: r.halo.x, green: r.halo.y, blue: r.halo.z, opacity: r.haloA)
        stars = r.stars; flies = r.flies
    }

    /// Palette for a local hour; smoothstep between the neighbouring keys.
    static func at(hour: Double) -> ForestPalette {
        let h = (hour.truncatingRemainder(dividingBy: 24) + 24).truncatingRemainder(dividingBy: 24)
        var i = 0
        while i < keys.count - 2 && keys[i + 1].hour <= h { i += 1 }
        let (h0, a) = keys[i], (h1, b) = keys[i + 1]
        let k0 = h1 == h0 ? 0 : (h - h0) / (h1 - h0)
        return ForestPalette(Raw.mix(a, b, k0 * k0 * (3 - 2 * k0)))
    }

    /// Always-On palette: near black, no stars or fireflies.
    static let wristDown = ForestPalette(aod)

    /// Local hour + minutes/60. Debug builds accept `-hour <value>` to fake the time of day.
    static func hour(of date: Date) -> Double {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-hour"), i + 1 < args.count, let v = Double(args[i + 1]) {
            return min(max(v, 0), 23.999)
        }
        #endif
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
    }

    /// The toucan's halo tint for a moment: follows the sky, or goes dark when the wrist is down.
    static func halo(at date: Date, wristDown: Bool) -> Color {
        wristDown ? Self.wristDown.halo : at(hour: hour(of: date)).halo
    }
}
