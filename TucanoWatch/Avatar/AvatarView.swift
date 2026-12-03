import SwiftUI

enum AvatarState: Sendable { case idle, working, waiting, blocked, done }
enum AvatarMood: Sendable { case neutral, happy }

/// A living agent avatar: a glass jewel in the agent's color that breathes, blinks, looks
/// around, works, waits, gets blocked and celebrates. `nil` definition → an empty glass circle
/// that still breathes. Draws a little past its frame (glow, hop, ribbons) without changing layout.
struct AvatarView: View {
    let definition: AvatarDefinition?
    let color: Color
    let state: AvatarState
    let mood: AvatarMood
    let size: CGFloat

    init(definition: AvatarDefinition?, color: Color, state: AvatarState, mood: AvatarMood = .neutral, size: CGFloat) {
        self.definition = definition
        self.color = color
        self.state = state
        self.mood = mood
        self.size = size
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    /// When the current state began (drives `done` celebrations and `working` turns).
    @State private var stateStart: Date?
    /// What was shown before the latest change, eased out over `AvatarMotion.blendSeconds`.
    @State private var blendFrom: BlendSource?

    private struct BlendSource: Equatable {
        let state: AvatarState
        let mood: AvatarMood
        /// The age the old state had, frozen when the state itself changed; nil = keep it running.
        let frozenAge: Double?
        let start: Date
    }

    /// WidgetKit renders a single still frame: draw the calm pose there.
    private static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")

    /// How far past the frame the drawing may reach.
    private static let overflow: CGFloat = 1.7

    var body: some View {
        let still = reduceMotion || isLuminanceReduced || Self.isExtension
        let interval = size < AvatarPainter.detailThreshold ? 1.0 / 15 : 1.0 / 30
        Color.clear
            .frame(width: size, height: size)
            .contentShape(Circle())
            .overlay {
                TimelineView(.animation(minimumInterval: interval, paused: still)) { timeline in
                    canvas(at: timeline.date, still: still)
                }
                .frame(width: size * Self.overflow, height: size * Self.overflow)
                .allowsHitTesting(false)
            }
            .onAppear {
                guard stateStart == nil else { return }
                // A hero avatar that appears done celebrates; small ones start at rest.
                let head = state == .done && size < 80 ? AvatarMotion.doneTurn : 0
                stateStart = Date().addingTimeInterval(-head)
            }
            .onChange(of: state) { old, _ in
                let now = Date()
                blendFrom = BlendSource(state: old, mood: mood, frozenAge: age(at: now), start: now)
                stateStart = now
            }
            .onChange(of: mood) { old, _ in
                blendFrom = BlendSource(state: state, mood: old, frozenAge: nil, start: Date())
            }
    }

    private func age(at date: Date) -> Double? {
        stateStart.map { max(0, date.timeIntervalSince($0)) }
    }

    private func canvas(at date: Date, still: Bool) -> some View {
        let painter = AvatarPainter(
            geometry: definition.map { AvatarSVG.geometry(for: $0.body.path) } ?? .circle,
            eyes: definition?.eyes,
            color: color,
            pose: pose(at: date, still: still),
            seed: seed,
            time: date.timeIntervalSince(AvatarMotion.epoch),
            size: size,
            still: still,
            hollow: definition == nil,
            night: isLuminanceReduced
        )
        return Canvas { context, canvasSize in
            painter.draw(&context, canvas: canvasSize)
        }
    }

    private var seed: UInt32 {
        AvatarMotion.hash(definition?.id ?? definition?.name ?? "tucano-glass")
    }

    private func pose(at date: Date, still: Bool) -> AvatarPose {
        let time = date.timeIntervalSince(AvatarMotion.epoch)
        let current = AvatarMotion.pose(time: time, state: state, mood: mood, seed: seed, stateAge: age(at: date), still: still)
        guard !still, let from = blendFrom else { return current }
        let t = date.timeIntervalSince(from.start) / AvatarMotion.blendSeconds
        guard t < 1 else { return current }
        let before = AvatarMotion.pose(time: time, state: from.state, mood: from.mood, seed: seed,
                                       stateAge: from.frozenAge ?? age(at: date), still: false)
        return AvatarPose.blend(before, current, AvatarMotion.smooth(t))
    }
}
