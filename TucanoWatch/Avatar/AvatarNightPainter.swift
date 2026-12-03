import SwiftUI

/// "Mata ao luar": the avatar with the wrist down. No glow, ribbons or glass: a near-black silhouette
/// with a rim in the agent's colour (bright top-left, fading to the bottom-right) and two lit eyes.
/// The "!" of a blocked bot is the only ember.
extension AvatarPainter {
    func drawNight(_ ctx: inout GraphicsContext, base: CGAffineTransform, scale k: CGFloat, shares: (body: Double, mark: Double)) {
        let b = geometry.bounds
        let u = max(b.width, b.height, 40) / 80
        let line = StrokeStyle(lineWidth: 3 * u, lineJoin: .round)
        let topLeft = CGPoint(x: b.minX, y: b.minY), bottomRight = CGPoint(x: b.maxX, y: b.maxY)

        if shares.body > 0.01 {
            var body = ctx
            body.concatenate(bodyTransform(base: base, offset: .zero, shrink: shares.body))
            body.fill(geometry.path, with: .color(NightInk.black))
            body.stroke(geometry.path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: color.opacity(0.75), location: 0),
                    .init(color: color.opacity(0.22), location: 0.55),
                    .init(color: color.opacity(0.08), location: 1),
                ]),
                startPoint: topLeft, endPoint: bottomRight), style: line)
            if let eyes, shares.body > 0.05 { drawNightEyes(&body, eyes: eyes, blur: 3 * u * k) }
        }

        if shares.mark > 0.01 {
            let mark = bangShape(grown: shares.mark)
            var m = ctx
            m.concatenate(bodyTransform(base: base, offset: .zero, shrink: 1))
            m.fill(mark.path, with: .color(NightInk.black))
            m.stroke(mark.path, with: .color(NightInk.ember.opacity(0.95)), style: StrokeStyle(lineWidth: 1.6 * u, lineJoin: .round))
        }
    }

    private func drawNightEyes(_ ctx: inout GraphicsContext, eyes: AvatarDefinition.Eyes, blur: CGFloat) {
        // Eyes live on the front of the body: gone once the back comes round.
        let facing = AvatarMotion.smooth(cos(pose.yaw) / 0.35)
        guard facing > 0.02 else { return }
        let parallax = -sin(pose.yaw - AvatarMotion.baseYaw) * 1.2
        for var spot in AvatarEyes.spots(eyes, pose: pose) {
            spot.x += parallax
            let path = AvatarEyes.path(arc: pose.arc, slit: pose.slit, spot: spot)
            var glow = ctx
            glow.opacity = 0.55 * facing
            glow.addFilter(.blur(radius: blur))
            glow.fill(path, with: .color(color))
            var lit = ctx
            lit.opacity = facing
            lit.fill(path, with: .color(color))
        }
    }
}
