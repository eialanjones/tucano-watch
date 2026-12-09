import SwiftUI

/// "Mata ao luar": Tuca with the wrist down. A moonlit disc with a near-black bird whose head and beak
/// are only a rim of light; an open eye when waiting on the person, a closed one otherwise.
/// `g` is already in the 0…200 figure frame. Matches `nightToucanSVG` in the preview.
enum TucaNight {
    static func draw(in g: inout GraphicsContext, scale: Double, rotation: Double, hop: Double,
                     waiting: Bool, pupil: CGPoint, pupilRadius: Double, mouth: Double = 0) {
        typealias G = TucaGeometry
        let moon = NightInk.moon
        let disc = G.disc()
        let discTL = CGPoint(x: 8, y: 8), discBR = CGPoint(x: 192, y: 192)

        var body = g
        body.translateBy(x: 100, y: 100)
        body.scaleBy(x: scale, y: scale)
        body.translateBy(x: -100, y: -100)

        body.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: moon.opacity(0.2), location: 0),
                .init(color: moon.opacity(0.1), location: 0.7),
                .init(color: moon.opacity(0.05), location: 1),
            ]),
            center: CGPoint(x: 8 + 0.38 * 184, y: 8 + 0.3 * 184), startRadius: 0, endRadius: 147.2))
        body.stroke(disc, with: .linearGradient(
            Gradient(colors: [moon.opacity(0.45), moon.opacity(0.08)]), startPoint: discTL, endPoint: discBR),
            lineWidth: 2)

        var bird = body
        bird.clip(to: disc)
        bird.translateBy(x: 0, y: hop)
        bird.translateBy(x: G.headCenter.x, y: G.headCenter.y)
        bird.rotate(by: .degrees(rotation))
        bird.translateBy(x: -G.headCenter.x, y: -G.headCenter.y)

        let head = G.circle(G.headCenter, G.headRadius)
        let headTL = CGPoint(x: G.headCenter.x - G.headRadius, y: G.headCenter.y - G.headRadius)
        let headBR = CGPoint(x: G.headCenter.x + G.headRadius, y: G.headCenter.y + G.headRadius)
        bird.fill(head, with: .color(NightInk.black))
        bird.stroke(head, with: rim(headTL, headBR, 0.7), style: StrokeStyle(lineWidth: 3, lineJoin: .round))

        let lower = G.lowerBeak(), upper = G.upperBeak()
        let lowerTL = CGPoint(x: 106.5, y: 112.8), lowerBR = CGPoint(x: 182.3, y: 139.7)
        let upperTL = CGPoint(x: 106.5, y: 52.6), upperBR = CGPoint(x: 186.4, y: 112.8)
        // The jaw turns around the hinge while the voice plays (a fixed small opening when the wrist is down).
        var jaw = bird
        jaw.translateBy(x: G.hinge.x, y: G.hinge.y)
        jaw.rotate(by: .degrees(mouth))
        jaw.translateBy(x: -G.hinge.x, y: -G.hinge.y)
        jaw.fill(lower, with: .color(Color(hex: "#120b05")))
        jaw.stroke(lower, with: rim(lowerTL, lowerBR, 0.7), style: StrokeStyle(lineWidth: 2.2, lineJoin: .round))
        bird.fill(upper, with: .color(Color(hex: "#1b1007")))
        var tip = bird
        tip.clip(to: upper)
        tip.fill(G.beakTip(), with: .color(NightInk.black))
        bird.stroke(upper, with: rim(upperTL, upperBR, 0.7), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))

        if waiting {
            let eye = G.circle(G.eyeCenter, G.eyeRadius)
            bird.fill(eye, with: .color(NightInk.black))
            bird.stroke(eye, with: .color(moon.opacity(0.55)), lineWidth: 2.4)
            bird.fill(G.circle(pupil, CGFloat(pupilRadius)), with: .color(moon.opacity(0.8)))
        } else {
            var arc = Path()
            arc.move(to: CGPoint(x: 64, y: 95))
            arc.addQuadCurve(to: CGPoint(x: 95, y: 95), control: CGPoint(x: 79.5, y: 106))
            bird.stroke(arc, with: .color(moon.opacity(0.62)), style: StrokeStyle(lineWidth: 4.2, lineCap: .round))
        }
    }

    /// Moon rim: bright top-left, fading to nothing bottom-right.
    private static func rim(_ a: CGPoint, _ b: CGPoint, _ top: Double) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(stops: [
                .init(color: NightInk.moon.opacity(top), location: 0),
                .init(color: NightInk.moon.opacity(0.18), location: 0.45),
                .init(color: NightInk.moon.opacity(0), location: 1),
            ]),
            startPoint: a, endPoint: b)
    }
}
