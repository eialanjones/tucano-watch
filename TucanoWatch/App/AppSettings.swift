import Foundation
import Observation

/// What the person chose on the watch. Kept on the watch only, in `UserDefaults`.
@Observable @MainActor
final class AppSettings {
    static let shared = AppSettings()
    static let speeds: [Double] = [1, 1.25, 1.5]

    private static let prefix = "settings."

    /// Read replies aloud by themselves when the watch has headphones.
    var voiceOn: Bool { didSet { Self.store(voiceOn, "voiceOn") } }
    /// Playback speed: 1, 1.25 or 1.5.
    var speed: Double { didSet { Self.store(speed, "speed") } }
    /// Each agent reads with the voice it has on the server (agents without one use the default voice).
    var ownVoices: Bool { didSet { Self.store(ownVoices, "ownVoices") } }
    /// An answer to a request starts with its short summary (and an echo of the request), not the whole reply.
    var briefFirst: Bool { didSet { Self.store(briefFirst, "briefFirst") } }
    /// After the summary, wait a few seconds for the person to answer.
    var followUp: Bool { didSet { Self.store(followUp, "followUp") } }
    /// A tap and a notice when a request takes longer than two minutes.
    var slowNotice: Bool { didSet { Self.store(slowNotice, "slowNotice") } }
    /// Larger reading text.
    var bigText: Bool { didSet { Self.store(bigText, "bigText") } }
    /// Each kind of notice has its own vibration while the app is open (Haptics.signature reads the same key).
    var hapticSignatures: Bool { didSet { Self.store(hapticSignatures, "hapticSignatures") } }

    /// Where speech goes when no agent is named: "tuca" (default), "auto" (the router) or "agent:<id>".
    var voiceTarget: String { didSet { Self.store(voiceTarget, "voiceTarget") } }

    /// The agent id behind "agent:<id>", nil for "tuca" and "auto".
    var fixedAgentId: String? {
        let tag = "agent:"
        guard voiceTarget.hasPrefix(tag) else { return nil }
        let id = String(voiceTarget.dropFirst(tag.count))
        return id.isEmpty ? nil : id
    }

    private init() {
        let d = UserDefaults.standard
        voiceOn = d.object(forKey: Self.prefix + "voiceOn") as? Bool ?? true
        let saved = d.double(forKey: Self.prefix + "speed")
        speed = Self.speeds.contains(saved) ? saved : 1.25
        ownVoices = d.object(forKey: Self.prefix + "ownVoices") as? Bool ?? true
        briefFirst = d.object(forKey: Self.prefix + "briefFirst") as? Bool ?? true
        followUp = d.object(forKey: Self.prefix + "followUp") as? Bool ?? true
        slowNotice = d.object(forKey: Self.prefix + "slowNotice") as? Bool ?? false
        bigText = d.object(forKey: Self.prefix + "bigText") as? Bool ?? false
        hapticSignatures = d.object(forKey: Self.prefix + "hapticSignatures") as? Bool ?? true
        voiceTarget = d.string(forKey: Self.prefix + "voiceTarget") ?? "tuca"
    }

    private static func store(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: prefix + key)
    }
}
