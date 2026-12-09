import Foundation
import WatchKit

/// "Espera ativa": after a spoken request, an extended runtime session keeps the app running with the wrist down, so the
/// answer can be refreshed in and read aloud through the headphones. The answer itself still goes through the one
/// arrival path (`refresh` → `syncAsks` → `arrive`); this class only keeps the app alive and the refreshing going.
@MainActor
final class HoldSession: NSObject, WKExtendedRuntimeSessionDelegate {
    private static let tick: Duration = .seconds(5)
    /// The hold gives up this long after the LAST request was sent.
    private static let maxAfterAsk: TimeInterval = 5 * 60
    /// With nothing working and nothing speaking, the hold ends after this long (room for the clip to start).
    private static let idleGrace: TimeInterval = 10
    /// With the answer arrived and the clip playing, the hold ends after this long at most (audio keeps playing anyway).
    private static let maxAfterAnswer: TimeInterval = 60

    private var session: WKExtendedRuntimeSession?
    private var loop: Task<Void, Never>?
    private var lastAskAt = Date()
    private var quietSince: Date?

    var isHolding: Bool { loop != nil }

    /// Starts holding (or, when already holding, only pushes the deadline back).
    func begin(model: AppModel) {
        lastAskAt = Date()
        quietSince = nil
        guard loop == nil else { return }
        let s = WKExtendedRuntimeSession()
        s.delegate = self
        s.start()
        session = s
        loop = Task { [weak self] in await self?.run(model: model) }
    }

    func end() {
        loop?.cancel()
        loop = nil
        quietSince = nil
        session?.delegate = nil
        if session?.state == .running || session?.state == .scheduled { session?.invalidate() }
        session = nil
    }

    // MARK: Loop

    private func run(model: AppModel) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.tick)
            guard !Task.isCancelled else { return }
            // refresh() ignores a call while another refresh is running, so this never doubles up with the 20 s polling.
            await model.refresh()
            guard !Task.isCancelled else { return }
            if shouldEnd(model: model) {
                end()
                return
            }
        }
    }

    private func shouldEnd(model: AppModel) -> Bool {
        let now = Date()
        if !AppSettings.shared.voiceOn || model.deviceKey == nil { return true }
        if now.timeIntervalSince(lastAskAt) > Self.maxAfterAsk { return true }
        if model.currentAsk != nil {
            quietSince = nil
            return false
        }
        let since = quietSince ?? now
        quietSince = since
        let quiet = now.timeIntervalSince(since)
        return SpeechPlayer.shared.isActive ? quiet > Self.maxAfterAnswer : quiet >= Self.idleGrace
    }

    // MARK: WKExtendedRuntimeSessionDelegate

    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {}

    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {}

    /// The system ended the session (time ran out, or it was refused): the loop would no longer be kept alive.
    nonisolated func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession, didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason, error: (any Error)?) {
        let id = ObjectIdentifier(extendedRuntimeSession)
        Task { @MainActor in
            guard let current = self.session, ObjectIdentifier(current) == id else { return }
            self.end()
        }
    }
}
