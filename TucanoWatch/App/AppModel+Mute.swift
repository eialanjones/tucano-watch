import Foundation
import Observation

/// Agents the person just silenced from a notification, until when. Kept here (an extension cannot hold state)
/// so the watch reflects the mute at once; the server's prefs take over once they load.
@Observable @MainActor
final class LocalMutes {
    static let shared = LocalMutes()
    private(set) var until: [String: Date] = [:]

    func set(_ agentId: String, until date: Date) { until[agentId] = date }
    func clear(_ agentId: String) { until[agentId] = nil }
    func prune(now: Date = .now) { until = until.filter { $0.value > now } }
}

extension AppModel {
    /// Agents silenced from a notification and not yet expired.
    var mutedUntil: [String: Date] {
        LocalMutes.shared.prune()
        return LocalMutes.shared.until
    }

    func isMuted(_ agentId: String?) -> Bool {
        guard let agentId else { return false }
        return mutedUntil[agentId] != nil
    }

    /// "Silenciar <Agente> 1 h": mutes the notification's agent for an hour. The local mute is set first and
    /// dropped if the server does not confirm.
    func muteAgent(_ info: PushInfo) async {
        guard let agentId = info.agentId, let api else {
            showNotice("Não consegui silenciar. Tente de novo.")
            return
        }
        LocalMutes.shared.set(agentId, until: Date().addingTimeInterval(3600))
        do {
            try await api.mute(MuteRequest(kind: "agent", id: agentId, for: "1h"))
            Haptics.success()
            let name = agent(agentId)?.name ?? "O agente"
            showNotice("\(name) silenciado por 1 h")
        } catch {
            LocalMutes.shared.clear(agentId)
            Haptics.failure()
            showNotice("Não consegui silenciar. Tente de novo.")
        }
    }
}
