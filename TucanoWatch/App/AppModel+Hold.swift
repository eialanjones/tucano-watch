import Foundation

/// "Espera ativa" (see HoldSession): the app stays running after a spoken request so its answer can be read aloud
/// with the wrist down. It follows "Falar sozinho com fone"; there is no setting of its own.
extension AppModel {
    /// Call right after a request was sent and tracked. Without headphones on the watch nothing would be spoken,
    /// so no session is started (and no battery is spent).
    func beginHold() {
        let speech = SpeechPlayer.shared
        speech.refreshRoute()
        guard AppSettings.shared.voiceOn, canSpeak, speech.hasHeadphones else { return }
        hold.begin(model: self)
    }

    func endHold() { hold.end() }
}
