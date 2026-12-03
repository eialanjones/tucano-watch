import Foundation

/// The briefing: the start of each new reply read one after the other, oldest first. One clip per reply, made by
/// the server; the next clip downloads while the current one plays (the same prefetching as a long reply's parts).
extension SpeechPlayer {
    /// Starts reading `items` from the first. `onRead` is called with each item's id once its clip ended or was
    /// skipped forward, so the caller can mark it read. Without headphones it fails on screen, like a reply.
    func startBrief(_ items: [WatchReplyItem], api: API, speed: Double, own: Bool, onRead: (@MainActor (String) -> Void)?) {
        briefRead = onRead
        // Its own task: leaving the screen that asked must not cut the audio session setup short.
        Task { [weak self] in
            await self?.launch(.brief(items), api: api, speed: speed, own: own, auto: false)
        }
    }

    /// The reply whose clip is playing (or loading, or failed).
    var briefCurrent: WatchReplyItem? {
        guard let items = briefItems, items.indices.contains(partIndex) else { return nil }
        return items[partIndex]
    }
}
