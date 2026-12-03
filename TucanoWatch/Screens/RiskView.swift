import SwiftUI

struct RiskView: View {
    let approval: PendingApproval
    @Environment(AppModel.self) private var model
    @State private var showCommand = false
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(approval.agentId) }

    var body: some View {
        ZStack {
            ForestBackground(scene: ForestScene(storm: true))
            ScrollView {
                VStack(spacing: 6) {
                    AvatarView(definition: agent?.avatar, color: agent?.tint ?? .tucanoRisk, state: .blocked, size: 48)
                    VStack(spacing: 2) {
                        Label("Alto risco", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(dim ? NightInk.ember : Color.tucanoRisk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(dim ? Color.clear : Color.tucanoRisk.opacity(0.2)))
                            .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1) } }
                        Text("Pode causar dano")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text(approval.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    if approval.command != nil {
                        Button("Ver o que vai rodar") {
                            Haptics.click()
                            showCommand = true
                        }
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .frame(minHeight: 40)
                        .disabled(model.busy)
                    }
                    Text("Só dá pra aprovar segurando.")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    HoldButton(tint: .tucanoRisk, busy: model.busy) {
                        Task { await model.decide(approval, approved: true, held: true) }
                    }
                    .padding(.top, 2)
                    Button {
                        Haptics.click()
                        Task { await model.decide(approval, approved: false) }
                    } label: {
                        Group {
                            if model.busy {
                                ProgressView()
                            } else {
                                Text("Recusar")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(model.busy)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
            }
        }
        .sheet(isPresented: $showCommand) {
            ScrollView {
                Text(approval.command ?? "")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .nightInkRoot()
            .debugWristDown()
        }
    }
}

/// Press and hold for 2 s; a liquid rises inside the circle. Releasing early drains it.
/// A light tick every 0.5 s while held. The press is a high-priority gesture, so the scroll view cannot steal it.
struct HoldButton: View {
    let tint: Color
    let busy: Bool
    let onComplete: () -> Void
    @State private var level: CGFloat = 0
    /// Resets by itself when the press ends or is cancelled (drift, disabled, wrist down).
    @GestureState private var pressing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dim

    private static let duration: Double = 2
    private static let tick: Duration = .milliseconds(500)
    private static let maxDrift: CGFloat = 60

    var body: some View {
        ZStack {
            Circle().fill(dim ? NightInk.black : tint.opacity(0.22))
            TimelineView(.animation(paused: reduceMotion || dim)) { context in
                Wave(level: level, phase: reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate * 4)
                    .fill(dim ? AnyShapeStyle(NightInk.black) : AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.75)], startPoint: .top, endPoint: .bottom)))
            }
            .clipShape(Circle())
            Circle().strokeBorder(dim ? NightInk.ember : tint, lineWidth: 2)
            if busy {
                ProgressView()
            } else {
                Text("Segure\naté encher")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: 88, height: 88)
        .contentShape(Circle())
        .highPriorityGesture(press)
        .disabled(busy)
        .onChange(of: pressing) { _, new in
            let animation: Animation = new ? .linear(duration: Self.duration) : .easeOut(duration: 0.3)
            withAnimation(animation) { level = new ? 1 : 0 }
        }
        .task(id: pressing) {
            // One run per press: letting go (or drifting away) changes `pressing` and cancels the run.
            guard pressing else { return }
            Haptics.start()
            var elapsed = 0.0
            while elapsed < Self.duration {
                try? await Task.sleep(for: Self.tick)
                if Task.isCancelled { return }
                elapsed += 0.5
                if elapsed < Self.duration { Haptics.click() }
            }
            Haptics.success()
            onComplete()
        }
        .accessibilityLabel("Segure para aprovar")
    }

    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($pressing) { value, state, _ in
                state = hypot(value.translation.width, value.translation.height) <= Self.maxDrift
            }
    }
}

/// A rectangle whose top edge is a gentle wave, filled up to `level` (0…1).
struct Wave: Shape {
    var level: CGFloat
    var phase: Double

    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let top = rect.maxY - rect.height * level
        let amplitude: CGFloat = (level > 0.02 && level < 0.98) ? 3 : 0
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX {
            let y = top + sin(Double(x / rect.width) * 2 * .pi * 1.5 + phase) * amplitude
            path.addLine(to: CGPoint(x: x, y: y))
            x += 3
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
