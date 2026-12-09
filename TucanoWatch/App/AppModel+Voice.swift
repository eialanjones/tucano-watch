import Foundation

extension AppModel {
    func startListening(_ intent: ListenIntent) {
        Haptics.click()
        // Ends any reading now, so a late audio-session deactivate cannot race the recorder's .record session.
        SpeechPlayer.shared.stop()
        screen = .listen(intent)
        ensureCapture(for: intent)
    }

    /// Starts the capture for `intent` unless one is already running for it. A capture for another intent is dropped.
    func ensureCapture(for intent: ListenIntent) {
        if let current = voice {
            if current.intent == intent { return }
            discardCapture()
        }
        let capture = VoiceCapture(intent: intent)
        voice = capture
        capture.task = Task { [weak self] in await self?.runCapture(capture) }
    }

    /// Throws the recording away (back button, or the screen was left by something else).
    func discardCapture() {
        guard let capture = voice else { return }
        capture.recorder.stop(discard: true)
        capture.task?.cancel()
        voice = nil
    }

    /// The screen moved away from "Ouvindo" (a notice, a deep link, the person going home) while still
    /// listening: drop the capture instead of recording unseen. Rebuilding the same screen never gets here,
    /// so the wrist going down cannot throw a sentence away. Once it is writing, the result is on its way.
    func screenChanged(to screen: Screen) {
        guard let capture = voice, capture.phase != .writing, screen != .listen(capture.intent) else { return }
        discardCapture()
    }

    private func runCapture(_ capture: VoiceCapture) async {
        Haptics.start()
        let audio = await capture.recorder.record()
        guard !capture.recorder.discarded, voice === capture else { return }
        if audio == nil && capture.recorder.micTaken {
            Haptics.failure()
            showNotice("Outro app usou o microfone. Fale de novo.")
            screen = origin(of: capture.intent)
            if voice === capture { voice = nil }
            return
        }
        capture.markWriting()
        // With the wrist down, "sent" is felt as a success tap instead of the stop click.
        if capture.wristDown { Haptics.success() } else { Haptics.stop() }
        await processVoice(audio, intent: capture.intent, micDenied: capture.recorder.permissionDenied,
                           silent: capture.recorder.heardNothing)
        if voice === capture { voice = nil }
    }

    func origin(of intent: ListenIntent) -> Screen {
        switch intent {
        case .command: .home
        case .decide(let id): .approval(id)
        case .answer(let id): .question(id)
        case .skill(let id): .skill(id)
        case .delivery(let id): .delivery(id)
        }
    }
}
