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

    private init() {
        let d = UserDefaults.standard
        voiceOn = d.object(forKey: Self.prefix + "voiceOn") as? Bool ?? true
        let saved = d.double(forKey: Self.prefix + "speed")
        speed = Self.speeds.contains(saved) ? saved : 1.25
        ownVoices = d.object(forKey: Self.prefix + "ownVoices") as? Bool ?? true
        bigText = d.object(forKey: Self.prefix + "bigText") as? Bool ?? false
    }

    private static func store(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: prefix + key)
    }
}
