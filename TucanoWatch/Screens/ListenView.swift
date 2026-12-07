import SwiftUI

/// The "Ouvindo" screen: a pure observer of `model.voice`. The recording itself lives in the model,
/// so the wrist going down or the screen being rebuilt never restarts it.
struct ListenView: View {
    let intent: ListenIntent
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim
    @Environment(\.scenePhase) private var scenePhase
    @State private var pill: Pill?
    @State private var pillSerial = 0
    @State private var wokeAt: Date?

    private struct Pill: Equatable {
        let text: String
        let serial: Int
    }

    /// Taps this soon after the wrist came up are the tap that woke the screen, not "send".
    private static let wakeTapGuard: TimeInterval = 0.6

    var body: some View {
        let capture = model.voice
        let phase = capture?.phase ?? .listening
        ZStack(alignment: .topLeading) {
            ForestBackground(focus: true)
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                Tuca(mode: tucaMode(phase), level: phase == .listening ? capture?.recorder.level ?? 0 : 0,
                     halo: ForestPalette.halo(at: Date(), wristDown: dim))
                    .frame(width: 110, height: 110)
                titleRow(phase, elapsed: capture?.recorder.elapsed ?? 0)
                if let hint = hint(phase, cutShort: capture?.recorder.wasCutShort ?? false) {
                    Text(hint)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                pillSlot
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { send() }
            BackButton {
                model.discardCapture()
                model.screen = model.origin(of: intent)
            }
        }
        .onAppear {
            // Safety net: a screen set without startListening (debug launch, deep link) still records.
            model.ensureCapture(for: intent)
            model.voice?.wristDown = dim
        }
        .onChange(of: dim) { old, new in
            model.voice?.wristDown = new
            if old && !new {
                wokeAt = .now
                continued()
            }
        }
        .onChange(of: scenePhase) { _, new in
            if new == .active { continued() }
        }
        .onChange(of: capture?.recorder.resumedAt) { _, new in
            if new != nil { show("Voltei a ouvir") }
        }
        .task(id: pill) {
            guard pill != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            pill = nil
        }
    }

    private func titleRow(_ phase: VoiceCapture.Phase, elapsed: TimeInterval) -> some View {
        HStack(spacing: 4) {
            Text(title(phase))
            if phase != .writing {
                Text("· \(Self.clock(elapsed))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 14, weight: .bold, design: .rounded))
    }

    /// Fixed-height slot so the pill fading in never moves the rest of the screen.
    private var pillSlot: some View {
        ZStack {
            if let pill {
                Text(pill.text)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .tucanoGlass()
                    .transition(.opacity)
            }
        }
        .frame(height: 20)
        .animation(.easeInOut(duration: 0.25), value: pill)
    }

    private func tucaMode(_ phase: VoiceCapture.Phase) -> TucaMode {
        switch phase {
        case .listening: .listening
        case .paused: .idle
        case .writing: .writing
        }
    }

    private func title(_ phase: VoiceCapture.Phase) -> String {
        switch phase {
        case .listening: "Ouvindo…"
        case .paused: "Pausei"
        case .writing: "Escrevendo…"
        }
    }

    private func hint(_ phase: VoiceCapture.Phase, cutShort: Bool) -> String? {
        switch phase {
        case .listening: "Toque pra enviar"
        case .paused: "Algo pegou o microfone"
        case .writing: cutShort ? "Enviando o que ouvi" : nil
        }
    }

    private func send() {
        guard let capture = model.voice, capture.phase != .writing else { return }
        if let wokeAt, Date.now.timeIntervalSince(wokeAt) < Self.wakeTapGuard { return }
        capture.recorder.stop()
    }

    /// The wrist came up or the app came back while still recording: tell the person it kept going.
    private func continued() {
        guard let capture = model.voice, capture.phase == .listening else { return }
        show("Continuei ouvindo")
    }

    private func show(_ text: String) {
        pillSerial += 1
        pill = Pill(text: text, serial: pillSerial)
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
