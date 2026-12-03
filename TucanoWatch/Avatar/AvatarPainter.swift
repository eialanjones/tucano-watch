import SwiftUI

/// Draws one avatar frame into a Canvas: a faux-3D glass jewel in the agent's color.
///
/// Volume: copies of the silhouette stacked toward the back along a screen-space vector that
/// follows the view (bottom-right at rest, swinging across as the body turns), filled in deeper
/// shades inside one layer so their overlaps never band. The front face is tinted glass: a
/// diagonal color gradient, a darker see-through core, a fresnel rim that glows inward, a bright
/// crescent along the top-left edge, an inner shadow along the lower edge and two speculars,
/// all clipped to the outline. Eyes, ribbons and the "!" mark are drawn on top.
struct AvatarPainter: Sendable {
    let geometry: AvatarGeometry
    let eyes: AvatarDefinition.Eyes?
    let color: Color
    let pose: AvatarPose
    let seed: UInt32
    let time: Double
    let size: CGFloat
    let still: Bool
    /// No definition: an empty, more transparent glass circle.
    let hollow: Bool
    /// Wrist down (Always On): a black silhouette with a coloured rim and lit eyes, see `AvatarNightPainter.swift`.
    var night = false

    /// Share of the avatar frame the body's larger side fills.
    static let fill: CGFloat = 0.74
    /// Below this size the avatar is drawn with fewer layers and no ribbons.
    static let detailThreshold: CGFloat = 40

    private var detailed: Bool { size >= Self.detailThreshold }

    func draw(_ ctx: inout GraphicsContext, canvas: CGSize) {
        let rgb = AvatarRGB(color, in: ctx.environment)
        let b = geometry.bounds
        let side = max(b.width, b.height)
        let k = size * Self.fill / side
        let base = CGAffineTransform(translationX: canvas.width / 2, y: canvas.height / 2)
            .scaledBy(x: k, y: k)
            .translatedBy(x: -b.midX, y: -b.midY)
        let shares = AvatarMotion.markShares(pose.bang)

        if night {
            drawNight(&ctx, base: base, scale: k, shares: shares)
            return
        }

        if detailed { drawGlow(&ctx, base: base, rgb: rgb, side: side, scale: k) }

        let ribbons = ribbonPieces()
        let runs = ribbons.isEmpty ? [] : AvatarPalette.ribbonRuns(for: rgb, seed: seed)
        if !ribbons.isEmpty { drawRibbons(&ctx, base: base, pieces: ribbons, runs: runs, front: false) }

        if shares.body > 0.01 {
            drawGlass(&ctx, path: geometry.path, bounds: b, rgb: rgb) { offset in
                bodyTransform(base: base, offset: offset, shrink: shares.body)
            }
            if let eyes, shares.body > 0.05 {
                var face = ctx
                face.concatenate(bodyTransform(base: base, offset: .zero, shrink: shares.body))
                drawEyes(&face, eyes: eyes)
            }
        }
        if shares.mark > 0.01 {
            let mark = bangShape(grown: shares.mark)
            drawGlass(&ctx, path: mark.path, bounds: mark.bounds, rgb: rgb) { offset in
                bodyTransform(base: base, offset: offset, shrink: 1)
            }
        }

        if !ribbons.isEmpty { drawRibbons(&ctx, base: base, pieces: ribbons, runs: runs, front: true) }
    }

    // MARK: Transforms

    /// Turning: the face narrows with the yaw and mirrors once the back comes round.
    private var yawScale: CGFloat { CGFloat(cos(pose.yaw) / cos(AvatarMotion.baseYaw)) }

    /// Screen-space direction of the volume, viewBox units per unit of depth.
    private var depthVector: CGPoint { CGPoint(x: -sin(pose.yaw), y: sin(pose.pitch)) }

    /// viewBox → canvas for the body: hop, lean and squash about the base, an optional shrink
    /// toward the centre (giving way to the mark), and a screen-space offset for a volume slice.
    func bodyTransform(base: CGAffineTransform, offset: CGPoint, shrink: Double) -> CGAffineTransform {
        let b = geometry.bounds
        let bx = b.midX, by = b.maxY
        var t = base
            .translatedBy(x: offset.x, y: offset.y + CGFloat(pose.lift))
            .translatedBy(x: bx, y: by)
            .rotated(by: CGFloat(pose.roll * .pi / 180))
            .scaledBy(x: CGFloat(pose.sx) * yawScale, y: CGFloat(pose.sy))
            .translatedBy(x: -bx, y: -by)
        if shrink < 0.999 {
            t = t.translatedBy(x: b.midX, y: b.midY)
                .scaledBy(x: CGFloat(shrink), y: CGFloat(shrink))
                .translatedBy(x: -b.midX, y: -b.midY)
        }
        return t
    }

    /// The ribbons follow the hop and squash but not the lean.
    private func ribbonTransform(base: CGAffineTransform) -> CGAffineTransform {
        let b = geometry.bounds
        return base
            .translatedBy(x: 0, y: CGFloat(pose.lift))
            .translatedBy(x: b.midX, y: b.maxY)
            .scaledBy(x: CGFloat(pose.sx), y: CGFloat(pose.sy))
            .translatedBy(x: -b.midX, y: -b.maxY)
    }

    // MARK: Glow

    private func drawGlow(_ ctx: inout GraphicsContext, base: CGAffineTransform, rgb: AvatarRGB, side: CGFloat, scale: CGFloat) {
        let c = geometry.center.applying(base)
        let center = CGPoint(x: c.x, y: c.y + CGFloat(pose.lift) * scale)
        let r = side * scale * 0.78
        let glow = rgb.glow(0.35)
        let gradient = Gradient(stops: [
            .init(color: glow.opacity(hollow ? 0.3 : 0.42), location: 0),
            .init(color: glow.opacity(0.14), location: 0.55),
            .init(color: glow.opacity(0), location: 1),
        ])
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                 with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: r))
    }

    // MARK: Glass

    private func drawGlass(_ ctx: inout GraphicsContext, path: Path, bounds b: CGRect, rgb: AvatarRGB, transform: (CGPoint) -> CGAffineTransform) {
        let u = max(b.width, b.height, 40) / 80 // line widths scale with the shape
        let depth = (detailed ? 8.5 : 6.5) * u
        let slices = detailed ? 6 : 2
        let dv = depthVector
        let topLeft = CGPoint(x: b.minX, y: b.minY), bottomRight = CGPoint(x: b.maxX, y: b.maxY)

        // Volume: back to front, opaque within one layer.
        var volume = ctx
        volume.opacity = hollow ? 0.7 : 0.96
        volume.drawLayer { layer in
            for i in stride(from: slices, through: 1, by: -1) {
                let f = CGFloat(i) / CGFloat(slices)
                var slice = layer
                slice.concatenate(transform(CGPoint(x: dv.x * depth * f, y: dv.y * depth * f)))
                let near = Double(1 - f)
                slice.fill(path, with: .linearGradient(
                    Gradient(colors: [rgb.deeper(0.55 - 0.3 * near).color, rgb.deeper(0.85 - 0.25 * near).color]),
                    startPoint: topLeft, endPoint: bottomRight))
                if detailed && i == slices {
                    // The far edge of the glass wall catches the light.
                    slice.stroke(path, with: .color(rgb.glow(0.6).opacity(0.35)), lineWidth: 0.7 * u)
                }
            }
            // Knock the face's footprint out, so only the side wall shows and the face's own
            // alpha alone decides how see-through the glass is.
            var cut = layer
            cut.concatenate(transform(.zero))
            cut.blendMode = .destinationOut
            cut.fill(path, with: .color(.black))
        }

        var face = ctx
        face.concatenate(transform(.zero))
        let faceAlpha = hollow ? 0.55 : 0.9
        face.fill(path, with: .linearGradient(
            Gradient(stops: [
                .init(color: rgb.glow(0.5).opacity(faceAlpha), location: 0),
                .init(color: rgb.opacity(faceAlpha * 0.95), location: 0.45),
                .init(color: rgb.deeper(0.4).opacity(faceAlpha), location: 1),
            ]),
            startPoint: topLeft, endPoint: bottomRight))

        var inner = face
        inner.clip(to: path)
        let w = b.width, h = b.height

        if detailed {
            // A darker see-through core, so the rims read brighter than the middle.
            let core = CGPoint(x: b.midX + w * 0.06, y: b.midY + h * 0.08)
            let r = max(w, h) * 0.55
            inner.fill(Path(b.insetBy(dx: -4, dy: -4)), with: .radialGradient(
                Gradient(colors: [rgb.deeper(0.55).opacity(hollow ? 0.45 : 0.3), rgb.deeper(0.55).opacity(0)]),
                center: core, startRadius: 0, endRadius: r))
            // Fresnel rim glowing inward (only the inner half of each stroke survives the clip).
            inner.stroke(path, with: .color(rgb.glow(0.75).opacity(0.16)), lineWidth: 9 * u)
            inner.stroke(path, with: .color(rgb.glow(0.85).opacity(0.22)), lineWidth: 4.5 * u)
            inner.stroke(path, with: .color(.white.opacity(0.42)), lineWidth: 1.5 * u)
            // Inner shadow along the lower edge.
            crescent(&inner, path: path, dx: -1.3 * u, dy: -2.8 * u, color: rgb.deeper(0.85).opacity(0.38))
            crescent(&inner, path: path, dx: -0.5 * u, dy: -1.1 * u, color: rgb.deeper(0.9).opacity(0.3))
        }

        // Bright crescent along the top-left edge.
        crescent(&inner, path: path, dx: 2.2 * u, dy: 3.0 * u, color: .white.opacity(detailed ? 0.16 : 0.22))
        crescent(&inner, path: path, dx: 0.7 * u, dy: 1.0 * u, color: .white.opacity(detailed ? 0.5 : 0.4))

        // Speculars.
        specular(&inner, center: CGPoint(x: b.minX + w * 0.34, y: b.minY + h * 0.2),
                 size: CGSize(width: w * 0.44, height: h * 0.2), degrees: -18, alpha: 0.72)
        if detailed {
            specular(&inner, center: CGPoint(x: b.minX + w * 0.72, y: b.minY + h * 0.82),
                     size: CGSize(width: w * 0.2, height: h * 0.07), degrees: -28, alpha: 0.32)
            // Crisp outer edge of the jewel.
            face.stroke(path, with: .color(rgb.glow(0.7).opacity(0.45)), lineWidth: 0.6 * u)
        }
    }

    /// The outline minus itself shifted: a thin crescent along the edges facing away from the shift.
    private func crescent(_ ctx: inout GraphicsContext, path: Path, dx: CGFloat, dy: CGFloat, color: Color) {
        ctx.drawLayer { layer in
            layer.fill(path, with: .color(color))
            layer.blendMode = .destinationOut
            layer.fill(path.offsetBy(dx: dx, dy: dy), with: .color(.black))
        }
    }

    private func specular(_ ctx: inout GraphicsContext, center: CGPoint, size: CGSize, degrees: Double, alpha: Double) {
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let turn = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: CGFloat(degrees * .pi / 180))
        let shape = Path(ellipseIn: rect).applying(turn)
        let top = CGPoint(x: 0, y: rect.minY).applying(turn), bottom = CGPoint(x: 0, y: rect.maxY).applying(turn)
        ctx.fill(shape, with: .linearGradient(
            Gradient(colors: [.white.opacity(alpha), .white.opacity(alpha * 0.25), .white.opacity(0)]),
            startPoint: top, endPoint: bottom))
    }

    // MARK: Eyes

    private func drawEyes(_ ctx: inout GraphicsContext, eyes: AvatarDefinition.Eyes) {
        // Eyes live on the front of the body: gone once the back comes round.
        let facing = AvatarMotion.smooth(cos(pose.yaw) / 0.35)
        guard facing > 0.02 else { return }
        let parallax = -sin(pose.yaw - AvatarMotion.baseYaw) * 1.2
        let pillness = max(0, 1 - pose.arc - pose.slit)
        let ink = AvatarRGB.ink
        for var spot in AvatarEyes.spots(eyes, pose: pose) {
            spot.x += parallax
            let path = AvatarEyes.path(arc: pose.arc, slit: pose.slit, spot: spot)
            let top = CGPoint(x: spot.x, y: spot.y - spot.h / 2), bottom = CGPoint(x: spot.x, y: spot.y + spot.h / 2)
            ctx.fill(path, with: .linearGradient(
                Gradient(colors: [ink.lighter(0.1).opacity(facing), ink.deeper(0.6).opacity(facing)]),
                startPoint: top, endPoint: bottom))
            guard detailed, pillness > 0.25 else { continue }
            // A glossy bead: a small highlight near the top of each eye.
            let hw = spot.w * 0.36, hh = min(spot.w * 0.5, spot.open * 0.22)
            let cy = spot.y + spot.shift - spot.open / 2 + hh * 0.9 + spot.w * 0.12
            let dot = CGRect(x: spot.x - spot.w * 0.12 - hw / 2, y: cy - hh / 2, width: hw, height: hh)
            ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.78 * facing * min(1, pillness * 1.5))))
        }
    }

    // MARK: Ribbons

    private func ribbonPieces() -> [AvatarRibbonPiece] {
        guard detailed, !still, pose.ribbons > 0.01 else { return [] }
        let g = geometry
        return AvatarRibbons.pieces(center: g.center, reach: { g.reach(along: $0) },
                                    presence: pose.ribbons, seed: seed, sweep: pose.sweep, cage: pose.cage)
    }

    private func drawRibbons(_ ctx: inout GraphicsContext, base: CGAffineTransform, pieces: [AvatarRibbonPiece], runs: [[AvatarRGB]], front: Bool) {
        guard !runs.isEmpty else { return }
        var layer = ctx
        layer.concatenate(ribbonTransform(base: base))
        for piece in pieces where piece.front == front {
            var path = Path()
            path.addLines(piece.points)
            path.closeSubpath()
            let run = runs[piece.ribbon % runs.count]
            let shade: (Double) -> Color = { t in
                let c = AvatarPalette.at(run, t)
                return (front ? c : c.deeper(0.18)).color
            }
            let a = piece.alongFrom, z = piece.alongTo
            let long = hypot(Double(piece.to.x - piece.from.x), Double(piece.to.y - piece.from.y)) > 0.01
            if long {
                layer.fill(path, with: .linearGradient(
                    Gradient(colors: [shade(a), shade((a + z) / 2), shade(z)]),
                    startPoint: piece.from, endPoint: piece.to))
            } else {
                layer.fill(path, with: .color(shade((a + z) / 2)))
            }
        }
    }

    // MARK: Mark

    /// The "!" of a blocked bot, about the body's centre, grown by `grown` 0…1, jumping and
    /// shaking with its alarm.
    func bangShape(grown g: Double) -> (path: Path, bounds: CGRect) {
        let b = geometry.bounds
        let u = AvatarMotion.clamp(Double(min(b.width, b.height)), 34, 78)
        let barW = 0.21 * u, barH = 0.5 * u, dot = 0.115 * u, gap = 0.1 * u
        let total = barH + gap + 2 * dot
        let alarm = AvatarMotion.bangAlarm(time: time, seed: seed, still: still)
        let lift = alarm.lift * u
        let barY = -total / 2 + barH / 2 + lift
        let dotY = total / 2 - dot + lift * 0.45 // the dot lags the bar, so the mark stretches
        var local = Path(roundedRect: CGRect(x: -barW / 2, y: barY - barH / 2, width: barW, height: barH),
                         cornerRadius: barW / 2)
        local.addEllipse(in: CGRect(x: -dot, y: dotY - dot, width: 2 * dot, height: 2 * dot))
        let place = CGAffineTransform(translationX: b.midX, y: b.midY)
            .rotated(by: CGFloat(alarm.turn))
            .scaledBy(x: CGFloat(g), y: CGFloat(g))
        let bounds = CGRect(x: Double(b.midX) - barW / 2 * g, y: Double(b.midY) + (-total / 2 + lift) * g,
                            width: barW * g, height: total * g)
        return (local.applying(place), bounds)
    }
}
