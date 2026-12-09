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
        bigText = d.object(forKey: Self.prefix + "bigText") as? Bool ?? false
        hapticSignatures = d.object(forKey: Self.prefix + "hapticSignatures") as? Bool ?? true
        voiceTarget = d.string(forKey: Self.prefix + "voiceTarget") ?? "tuca"
    }

    private static func store(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: prefix + key)
    }
}
