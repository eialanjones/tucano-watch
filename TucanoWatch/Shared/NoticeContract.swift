import Foundation

// Mirror of the server's `src/shared/attention.ts`. Every field decodes leniently: a newer or older server
// never breaks the state or the prefs, unknown words become `.unknown` or a default.

extension KeyedDecodingContainer {
    /// Nil when the key is missing, null, or holds something this build cannot read.
    func lossy<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}

/// A string enum that falls back to `.unknown` for a value it does not know.
enum NoticeType: String, Codable, Hashable, Sendable {
    case approvalRisk = "approval_risk"
    case approval
    case question
    case reviewForMe = "review_for_me"
    case deliveryForMe = "delivery_for_me"
    case taskSuggested = "task_suggested"
    case raisedHand = "raised_hand"
    case failed
    case goalAlert = "goal_alert"
    case accountLimit = "account_limit"
    case mention
    case directMessage = "direct_message"
    case doneMine = "done_mine"
    case doneAuto = "done_auto"
    case routineResult = "routine_result"
    case digest
    case unknown

    /// The 16 types the server sends, in the order of the server's list.
    static let known: [NoticeType] = [
        .approvalRisk, .approval, .question, .reviewForMe, .deliveryForMe, .taskSuggested, .raisedHand, .failed,
        .goalAlert, .accountLimit, .mention, .directMessage, .doneMine, .doneAuto, .routineResult, .digest,
    ]

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = NoticeType(rawValue: raw) ?? .unknown
    }

    init(wire: String?) { self = wire.flatMap(NoticeType.init(rawValue:)) ?? .unknown }
}

enum NoticeLevel: String, Codable, Hashable, Sendable { case call, quiet, off }

enum AgentLevel: String, Codable, Hashable, Sendable { case priority, normal, quiet }

enum NoticePreset: String, Codable, Hashable, Sendable {
    case needsMe = "needs_me"
    case everything
    case focus
}

/// The four ways a notice is felt on the wrist.
enum HapticGroup: String, Hashable, Sendable, CaseIterable {
    case needsYou, wentWrong, finished, summary
}

extension NoticeType {
    /// The wrist signature of this type; nil for a type this build does not know (no haptic at all).
    var hapticGroup: HapticGroup? {
        switch self {
        case .approvalRisk, .approval, .question, .reviewForMe, .deliveryForMe, .taskSuggested, .raisedHand,
             .mention, .directMessage:
            .needsYou
        case .failed, .goalAlert, .accountLimit:
            .wentWrong
        case .doneMine, .doneAuto, .routineResult:
            .finished
        case .digest:
            .summary
        case .unknown:
            nil
        }
    }
}

/// "agent" | "conversation" | "type"; `until` is ms since 1970, nil = until turned back on.
struct Mute: Codable, Hashable, Sendable {
    let kind: String
    let id: String
    let until: Double?
}

struct QuietHours: Codable, Hashable, Sendable {
    var from: String // "HH:MM"
    var to: String
    var tz: String // IANA
    var allow: [String]
}

struct DigestTime: Codable, Hashable, Sendable {
    var at: String // "HH:MM"
    var tz: String
}

struct AttentionPrefs: Codable, Hashable, Sendable {
    var preset: NoticePreset = .needsMe
    var types: [String: NoticeLevel] = [:]
    var agents: [String: AgentLevel] = [:]
    var mutes: [Mute] = []
    var quiet: QuietHours?
    var presence: Bool = true
    var batchMinutes: Int = 0
    var channels: [String: Bool] = [:]
    var sounds: Bool = true
    var digest: DigestTime?
    var escalateHours: Int = 4
    var dismissed: [String] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case preset, types, agents, mutes, quiet, presence, batchMinutes, channels, sounds, digest, escalateHours, dismissed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        preset = c.lossy(NoticePreset.self, forKey: .preset) ?? .needsMe
        types = (c.lossy([String: String].self, forKey: .types) ?? [:]).compactMapValues(NoticeLevel.init(rawValue:))
        agents = (c.lossy([String: String].self, forKey: .agents) ?? [:]).compactMapValues(AgentLevel.init(rawValue:))
        mutes = c.lossy([Mute].self, forKey: .mutes) ?? []
        quiet = c.lossy(QuietHours.self, forKey: .quiet)
        presence = c.lossy(Bool.self, forKey: .presence) ?? true
        batchMinutes = c.lossy(Int.self, forKey: .batchMinutes) ?? 0
        channels = c.lossy([String: Bool].self, forKey: .channels) ?? [:]
        sounds = c.lossy(Bool.self, forKey: .sounds) ?? true
        digest = c.lossy(DigestTime.self, forKey: .digest)
        escalateHours = c.lossy(Int.self, forKey: .escalateHours) ?? 4
        dismissed = c.lossy([String].self, forKey: .dismissed) ?? []
    }
}

/// Per-device limits: whether the phone and the watch receive notices, and the loudest level the device may use.
struct DeviceAttention: Codable, Hashable, Sendable {
    var phone: Bool?
    var watch: Bool?
    /// "call" | "quiet"
    var max: NoticeLevel?

    init(phone: Bool? = nil, watch: Bool? = nil, max: NoticeLevel? = nil) {
        self.phone = phone
        self.watch = watch
        self.max = max
    }

    private enum CodingKeys: String, CodingKey { case phone, watch, max }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phone = c.lossy(Bool.self, forKey: .phone)
        watch = c.lossy(Bool.self, forKey: .watch)
        max = c.lossy(NoticeLevel.self, forKey: .max)
    }
}

struct WatchPrefs: Codable, Hashable, Sendable {
    var prefs: AttentionPrefs
    var device: DeviceAttention?
    /// How many notices of each type arrived this week, keyed by the type's wire name.
    var weekCounts: [String: Int]?

    private enum CodingKeys: String, CodingKey { case prefs, device, weekCounts }

    init(prefs: AttentionPrefs, device: DeviceAttention? = nil, weekCounts: [String: Int]? = nil) {
        self.prefs = prefs
        self.device = device
        self.weekCounts = weekCounts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        prefs = c.lossy(AttentionPrefs.self, forKey: .prefs) ?? AttentionPrefs()
        device = c.lossy(DeviceAttention.self, forKey: .device)
        weekCounts = c.lossy([String: Int].self, forKey: .weekCounts)
    }
}

/// The body of `PUT prefs`: only the fields set are sent. `clearQuiet` / `clearDigest` send an explicit null.
struct PrefsPatch: Encodable, Sendable {
    var preset: NoticePreset?
    var types: [String: NoticeLevel]?
    var agents: [String: AgentLevel]?
    var mutes: [Mute]?
    var quiet: QuietHours?
    var clearQuiet = false
    var presence: Bool?
    var batchMinutes: Int?
    var channels: [String: Bool]?
    var sounds: Bool?
    var digest: DigestTime?
    var clearDigest = false
    var escalateHours: Int?
    var dismissed: [String]?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case preset, types, agents, mutes, quiet, presence, batchMinutes, channels, sounds, digest, escalateHours, dismissed
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(preset, forKey: .preset)
        try c.encodeIfPresent(types, forKey: .types)
        try c.encodeIfPresent(agents, forKey: .agents)
        try c.encodeIfPresent(mutes, forKey: .mutes)
        if clearQuiet { try c.encodeNil(forKey: .quiet) } else { try c.encodeIfPresent(quiet, forKey: .quiet) }
        try c.encodeIfPresent(presence, forKey: .presence)
        try c.encodeIfPresent(batchMinutes, forKey: .batchMinutes)
        try c.encodeIfPresent(channels, forKey: .channels)
        try c.encodeIfPresent(sounds, forKey: .sounds)
        if clearDigest { try c.encodeNil(forKey: .digest) } else { try c.encodeIfPresent(digest, forKey: .digest) }
        try c.encodeIfPresent(escalateHours, forKey: .escalateHours)
        try c.encodeIfPresent(dismissed, forKey: .dismissed)
    }
}

/// The wire body of `PUT prefs`. `clearDevice` sends an explicit `"device": null`, dropping this watch's override.
struct SavePrefsRequest: Encodable, Sendable {
    let prefs: PrefsPatch?
    let device: DeviceAttention?
    var clearDevice = false

    private enum CodingKeys: String, CodingKey { case prefs, device }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(prefs, forKey: .prefs)
        if clearDevice { try c.encodeNil(forKey: .device) } else { try c.encodeIfPresent(device, forKey: .device) }
    }
}

/// `POST mute`: `for` is "1h" and similar; nil mutes until turned back on.
struct MuteRequest: Codable, Hashable, Sendable {
    let kind: String // "agent" | "conversation" | "type"
    let id: String
    let `for`: String?
}
