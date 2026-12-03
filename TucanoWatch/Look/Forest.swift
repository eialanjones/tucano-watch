import SwiftUI

/// What the forest should look like right now. Every numeric field glides to its new value in 0.6 s
/// whenever the scene changes (see `ForestGlide`).
struct ForestScene: Equatable {
    var lift: Double = 0      // 0 Início, 1 Hoje, 2 Ritmo — climbing the tree
    var pan: Double = 0       // 0 Início, 1 Respostas — walking right along the branch
    var focus = false         // foliage sinks 14
    var reading = false       // focus + black 34% scrim over the forest (long text screens)
    var light: Color? = nil   // an agent's colour falling from the top-left
    var storm = false         // risky action
    var offline = false       // fog + desaturate
    var rustle: Date? = nil   // strong leaf shake for 1.6 s
    var burst: Date? = nil    // fireflies rise for 2.2 s, leaves rustle with it
    /// lift and pan follow a finger (the Home deck measures its pages): use them as given, no glide.
    var tracked = false

    /// Same scene apart from where the camera is.
    func sameMood(as other: ForestScene) -> Bool {
        var a = self, b = other
        a.lift = 0; a.pan = 0; b.lift = 0; b.pan = 0
        return a == b
    }
}

/// The eased numbers of a scene. `from` + `since` describe a glide toward the current target, so the
/// Canvas can evaluate it per frame from the TimelineView date.
struct ForestGlide {
    struct Values: Equatable {
        var lift = 0.0, pan = 0.0, focus = 0.0, read = 0.0, storm = 0.0, light = 0.0

        init(_ s: ForestScene) {
            lift = s.lift; pan = s.pan; focus = (s.focus || s.reading) ? 1 : 0
            read = s.reading ? 1 : 0; storm = s.storm ? 1 : 0; light = s.light == nil ? 0 : 1
        }

        func mixed(to o: Values, _ k: Double) -> Values {
            var v = self
            v.lift += (o.lift - lift) * k; v.pan += (o.pan - pan) * k; v.focus += (o.focus - focus) * k
            v.read += (o.read - read) * k; v.storm += (o.storm - storm) * k; v.light += (o.light - light) * k
            return v
        }
    }

    static let duration = 0.6

    var from: Values
    /// The target the glide is heading to: the scene values it was last re-based on.
    var to: Values
    var since: Date = .distantPast

    func value(at date: Date, toward target: Values) -> Values {
        let p = min(max(date.timeIntervalSince(since) / Self.duration, 0), 1)
        return from.mixed(to: target, p * p * (3 - 2 * p))
    }
}

/// Full-screen background: a window onto the forest the toucan lives in. Flat cut-paper layers (sky,
/// far canopy, mid and near leaves, hanging branches) coloured by the real hour, seen from different
/// places and moods through a `ForestScene`.
struct ForestBackground: View {
    let scene: ForestScene

    init(scene: ForestScene) {
        self.scene = scene
        let values = ForestGlide.Values(scene)
        _glide = State(initialValue: ForestGlide(from: values, to: values))
        _lastLight = State(initialValue: scene.light)
    }

    init(focus: Bool = false, offline: Bool = false, rustle: Date? = nil) {
        self.init(scene: ForestScene(focus: focus, offline: offline, rustle: rustle))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    @State private var glide: ForestGlide
    /// Last agent colour seen, so the light can fade out after `scene.light` goes back to nil.
    @State private var lastLight: Color?

    private static let rustleDuration = 1.6
    private static let burstDuration = 2.2

    var body: some View {
        let still = reduceMotion || isLuminanceReduced
        Group {
            if still {
                TimelineView(.everyMinute) { frame($0.date, still: true) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { frame($0.date, still: false) }
            }
        }
        .overlay(Color(hex: "#9aa3ad").opacity(scene.offline ? 0.22 : 0))
        .saturation(scene.offline ? 0.4 : 1)
        .animation(.easeInOut(duration: 0.6), value: scene.offline)
        .background(Color.black)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: scene) { old, new in
            // A finger moving the camera changes the scene every frame: nothing to glide, so no state write.
            if old.tracked, new.tracked, old.sameMood(as: new) { return }
            let now = Date()
            var from = glide.value(at: now, toward: ForestGlide.Values(old))
            // The camera was following a finger: start any glide from where it actually was.
            if old.tracked { from.lift = old.lift; from.pan = old.pan }
            glide = ForestGlide(from: from, to: ForestGlide.Values(new), since: now)
            if let c = new.light { lastLight = c }
        }
    }

    private func frame(_ date: Date, still: Bool) -> some View {
        let wristDown = isLuminanceReduced
        var palette = wristDown ? ForestPalette.wristDown : ForestPalette.at(hour: ForestPalette.hour(of: date))
        let target = ForestGlide.Values(scene)
        // When the scene has changed but onChange has not re-based the glide yet, keep easing toward the glide's own target.
        var v = still ? target : glide.value(at: date, toward: glide.to)
        if scene.tracked { v.lift = scene.lift; v.pan = scene.pan }
        if !wristDown { palette = palette.stormed(v.storm) }

        func age(_ start: Date?, _ limit: Double) -> Double? {
            guard let a = start.map({ date.timeIntervalSince($0) }), a >= 0, a < limit else { return nil }
            return a
        }
        let rustleAge = [age(scene.rustle, Self.rustleDuration), age(scene.burst, Self.rustleDuration)]
            .compactMap { $0 }.min()
        let f = ForestCanvas.Frame(
            t: date.timeIntervalSinceReferenceDate, still: still, wristDown: wristDown,
            lift: v.lift, pan: v.pan, sink: v.focus, focus: v.focus, read: v.read, storm: v.storm,
            lightStrength: v.light, light: scene.light ?? lastLight,
            rustleAge: rustleAge, burstAge: age(scene.burst, Self.burstDuration + 0.8))
        return Canvas { context, size in
            ForestCanvas.draw(&context, size: size, palette: palette, frame: f)
        }
    }
}
