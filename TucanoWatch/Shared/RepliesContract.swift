import Foundation

// Wire types for the replies inbox (`/api/watch/replies`, `/api/watch/speech/brief`).
// Shared with the widget extension, which reads the summary from the App Group copy of the state.

/// One finished agent reply, as a row of the inbox: only what a list needs.
struct WatchReplyItem: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let agentId: String?
    let at: Double // ms since 1970
    /// The first sentence, plain text.
    let lead: String
    let minutes: Int
    /// Made by an agent on its own schedule, not asked for by the person.
    let routine: Bool
    var unread: Bool

    func markedRead() -> WatchReplyItem {
        WatchReplyItem(id: id, agentId: agentId, at: at, lead: lead, minutes: minutes, routine: routine, unread: false)
    }

    func markedUnread() -> WatchReplyItem {
        WatchReplyItem(id: id, agentId: agentId, at: at, lead: lead, minutes: minutes, routine: routine, unread: true)
    }
}

extension WatchReplyItem {
    var date: Date { Date(timeIntervalSince1970: at / 1000) }

    /// "00:24": 24 h, two digits, the same on every watch language.
    var timeText: String { ReplyClock.hhmm(date) }

    /// "desde 08:40" for today, "desde ontem, 08:40" for yesterday, "desde 03/12" for anything older.
    var sinceText: String {
        let calendar = ReplyClock.calendar
        if calendar.isDateInToday(date) { return "desde \(timeText)" }
        if calendar.isDateInYesterday(date) { return "desde ontem, \(timeText)" }
        let parts = calendar.dateComponents([.day, .month], from: date)
        return String(format: "desde %02d/%02d", parts.day ?? 0, parts.month ?? 0)
    }
}

/// Time formatting for the replies UI: fixed pt_BR calendar, 24 h clock.
enum ReplyClock {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "pt_BR")
        return calendar
    }

    static func hhmm(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}

/// Body of `POST /api/watch/replies/read`: marks the replies up to this time (ms since 1970) as read.
struct ReadAllRepliesRequest: Encodable, Sendable {
    let upTo: Int64
}

struct WatchReplyPage: Codable, Sendable {
    let items: [WatchReplyItem]
    let more: Bool
}

/// What `WatchState` carries about the inbox: how many are unread and the newest unread one.
struct WatchRepliesSummary: Codable, Hashable, Sendable {
    let unread: Int
    let latest: WatchReplyItem?

    static let empty = WatchRepliesSummary(unread: 0, latest: nil)
}

struct ReadAllRepliesResponse: Codable, Sendable {
    let ok: Bool
    let count: Int?
}
