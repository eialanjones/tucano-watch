import Foundation
import Observation

/// One voice recording, owned by the model (not by the "Ouvindo" screen), so the wrist going down
/// and the screen being rebuilt never lose what the person said. The screen only observes it.
@Observable @MainActor
final class VoiceCapture {
    enum Phase { case listening, paused, writing }

    let intent: ListenIntent
    let recorder = Recorder()
    /// Kept current by the screen: the wrist is down, so the end haptic should be the "sent" one.
    var wristDown = false
    private(set) var isWriting = false
    var task: Task<Void, Never>?

    init(intent: ListenIntent) {
        self.intent = intent
    }

    var phase: Phase {
        if isWriting { return .writing }
        return recorder.paused ? .paused : .listening
    }

    func markWriting() { isWriting = true }
}
