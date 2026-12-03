import SwiftUI

/// Geometry and colours of Tuca, the toucan from the app icon. Everything lives in a 0…200
/// frame (the old orb frame); the icon's 1024 square maps to 8…192 and the disc is its
/// inscribed circle. Only SwiftUI/Foundation so it also compiles into the widget extension.
enum TucaGeometry {
    static let discCenter = CGPoint(x: 100, y: 100)
    static let discRadius: CGFloat = 92
    static let headCenter = CGPoint(x: 51.1, y: 132.8)
    static let headRadius: CGFloat = 77.7
    static let eyeCenter = CGPoint(x: 79.5, y: 95)
    static let eyeRadius: CGFloat = 26.4
    /// Pupil radius at rest.
    static let pupilRadius: CGFloat = 10.2
    /// Where the beak opens (the jaw hinge).
    static let hinge = CGPoint(x: 106.5, y: 112.8)
    /// Look used when the caller gives no gaze (unit-ish vector in screen axes).
    static let restLook = CGVector(dx: 0.6, dy: 0.05)

    static let ink = Color(hex: "#121212")
    static let cream = Color(hex: "#f1ece2")
    static let creamLight = Color(hex: "#fbf8f2")
    static let creamShade = Color(hex: "#e2dbcd")
    static let orange = Color(hex: "#ff8c22")
    static let red = Color(hex: "#e2531c")

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    static func disc() -> Path { circle(discCenter, discRadius) }

    /// Upper beak: `M106.5 52.6 C140 51.5 167 66 179.6 88.9 Q184.5 98 186.4 112.8 L106.5 112.8 Z`.
    static func upperBeak() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 106.5, y: 52.6))
        p.addCurve(to: CGPoint(x: 179.6, y: 88.9), control1: CGPoint(x: 140, y: 51.5), control2: CGPoint(x: 167, y: 66))
        p.addQuadCurve(to: CGPoint(x: 186.4, y: 112.8), control: CGPoint(x: 184.5, y: 98))
        p.addLine(to: CGPoint(x: 106.5, y: 112.8))
        p.closeSubpath()
        return p
    }

    /// Lower beak: `M106.5 112.8 L182.3 112.8 C178 127 152 137.5 106.5 139.7 Z`.
    static func lowerBeak() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 106.5, y: 112.8))
        p.addLine(to: CGPoint(x: 182.3, y: 112.8))
        p.addCurve(to: CGPoint(x: 106.5, y: 139.7), control1: CGPoint(x: 178, y: 127), control2: CGPoint(x: 152, y: 137.5))
        p.closeSubpath()
        return p
    }

    /// Dark tip of the upper beak (clipped to the upper beak when drawn).
    static func beakTip() -> Path { circle(CGPoint(x: 181.4, y: 115.8), 22.5) }

    /// Happy eye: `M66 100 Q79.5 82 93 100`.
    static func happyEye() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 66, y: 100))
        p.addQuadCurve(to: CGPoint(x: 93, y: 100), control: CGPoint(x: 79.5, y: 82))
        return p
    }

    /// Sleeping eye: `M66 95 Q79.5 105 93 95`.
    static func sleepingEye() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 66, y: 95))
        p.addQuadCurve(to: CGPoint(x: 93, y: 95), control: CGPoint(x: 79.5, y: 105))
        return p
    }
}
