import Foundation

// Wire contract of `GET /api/watch/usage?tz=<minutes east of UTC>`. Do not rename fields.
// Timestamps are ms since 1970 (0 = unknown); `used` and `pace` are fractions 0...1.

struct WatchUsageWindow: Codable, Hashable, Sendable {
    let minutes: Double
    let used: Double
    let pace: Double
    let resetsAt: Double
}

struct WatchUsageLogin: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let week: WatchUsageWindow?
    let short: WatchUsageWindow?
    let readAt: Double?

    /// The login's own window of that length: 10080 = week, 300 = 5 hours.
    func window(minutes: Double) -> WatchUsageWindow? {
        minutes == UsageWindowLength.week ? week : short
    }
}

enum UsageWindowLength {
    static let week: Double = 10080
    static let session: Double = 300
}

struct WatchUsagePaceWindow: Codable, Hashable, Sendable {
    let minutes: Double
    let used: Double
    let pace: Double
    let counted: Double
    let firstResetAt: Double
}

struct WatchUsageSpare: Codable, Hashable, Sendable {
    let loginId: String
    let name: String
    let left: Double
    let resetsAt: Double
}

struct WatchUsageAgent: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let color: String // "#rrggbb"
    let avatar: AvatarDefinition?
    let tokens: Double
    let apiUsd: Double
}

struct WatchUsageDayBar: Codable, Identifiable, Hashable, Sendable {
    let start: Double
    let tokens: Double
    var id: Double { start }
}

struct WatchUsageModelShare: Codable, Identifiable, Hashable, Sendable {
    let name: String
    let share: Double
    var id: String { name }
}

struct WatchUsageDay: Codable, Hashable, Sendable {
    let start: Double
    let total: Double
    let apiUsd: Double
    let sameHourYesterday: Double
    let agents: [WatchUsageAgent] // biggest first
    let week: [WatchUsageDayBar] // 7 local days, oldest first, last = today
    let models: [WatchUsageModelShare] // biggest first
}

struct WatchUsagePace: Codable, Hashable, Sendable {
    let windows: [WatchUsagePaceWindow] // empty when fewer than 2 accounts reported
    let verdict: String? // "ok" | "over"
    let logins: [WatchUsageLogin]
    let spare: WatchUsageSpare?
}

struct WatchUsage: Codable, Hashable, Sendable {
    let now: Double
    let day: WatchUsageDay
    let pace: WatchUsagePace
}
