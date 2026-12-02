import Foundation

extension AppModel {
    var canSpeak: Bool { state?.me.voice == true }

    /// Starts reading a reply by itself, once per reply, only when the person turned it on, the server has a voice
    /// and headphones are already connected. Without them nothing plays.
    func autoRead(_ reply: WatchReply, settings: AppSettings, speech: SpeechPlayer) {
        guard screen.keepsReading else { return }
        guard settings.voiceOn, canSpeak, let api, !speech.hasAutoRead(reply.id) else { return }
        speech.start(reply, agentId: reply.agentId, api: api, speed: settings.speed, own: settings.ownVoices, auto: true)
    }

    /// Reads a reply on purpose ("Ouvir"). Says why when it cannot play.
    func readAloud(_ reply: WatchReply, settings: AppSettings, speech: SpeechPlayer) {
        guard screen.keepsReading, let api else { return }
        speech.start(reply, agentId: reply.agentId, api: api, speed: settings.speed, own: settings.ownVoices, auto: false)
    }

    func openReply(_ payload: ReplyPayload) {
        Haptics.click()
        screen = .reply(payload)
    }

    func openReadAloud(_ payload: ReplyPayload) {
        Haptics.click()
        screen = .readAloud(payload)
    }
}
