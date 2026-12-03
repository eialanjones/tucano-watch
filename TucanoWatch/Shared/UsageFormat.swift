import Foundation

/// pt-BR words for the usage screens: token amounts, reset times (in the watch's own time zone), read ages.
enum UsageFormat {
    private static let locale = Locale(identifier: "pt_BR")

    static func number(_ value: Double, fractions: ClosedRange<Int> = 0...0) -> String {
        value.formatted(.number.precision(.fractionLength(fractions)).locale(locale))
    }

    /// 93_000_000 → ("93", "mi"); 850 → ("850", "").
    static func tokenParts(_ n: Double) -> (value: String, unit: String) {
        let steps: [(Double, String)] = [(1e9, "bi"), (1e6, "mi"), (1e3, "mil")]
        guard var index = steps.firstIndex(where: { n >= $0.0 }) else { return (number(n.rounded()), "") }
        // 999 999 would round to "1.000 mil": once the rounded value reaches 1000, use the next unit up.
        if index > 0 {
            let v = n / steps[index].0
            let scale: Double = v >= 10 ? 1 : 10
            if (v * scale).rounded() / scale >= 1000 { index -= 1 }
        }
        let (size, unit) = steps[index]
        let v = n / size
        return (number(v, fractions: v >= 10 ? 0...0 : 0...1), unit)
    }

    static func tokens(_ n: Double) -> String {
        let p = tokenParts(n)
        return p.unit.isEmpty ? p.value : "\(p.value) \(p.unit)"
    }

    static func dollars(_ usd: Double) -> String { "US$ \(number(usd.rounded()))" }

    /// "US$ 758", "US$ 9,9 mil", "US$ 12 mil", "US$ 1,4 mi": same units and rounding as `tokenParts`.
    static func dollarsShort(_ usd: Double) -> String {
        guard usd >= 1000 else { return dollars(usd) }
        let p = tokenParts(usd)
        return "US$ \(p.value) \(p.unit)"
    }

    static func percent(_ fraction: Double) -> Int { Int((fraction * 100).rounded()) }

    /// The line under the ring: how today compares with yesterday up to the same hour.
    static func comparison(total: Double, sameHourYesterday: Double) -> (lead: String?, rest: String) {
        guard sameHourYesterday > 0 else { return (nil, "Primeiro uso desde ontem") }
        let ratio = total / sameHourYesterday
        if ratio < 1 { return (nil, "Menos que ontem até esta hora") }
        return ("\(number(ratio, fractions: 0...1))×", " o de ontem até esta hora")
    }

    static func modelName(_ raw: String) -> String {
        raw.prefix(1).uppercased() + raw.dropFirst()
    }

    // MARK: Times

    /// "hoje 12:00", "amanhã 9:00", "ter 23:00" for the future; "zerou 9:00" once it has passed.
    static func resetWords(_ ms: Double, now: Date = Date()) -> String {
        guard ms > 0 else { return "sem horário" }
        let date = Date(timeIntervalSince1970: ms / 1000)
        let time = localFormat(date, hourMinuteFormatter)
        if date <= now { return "zerou \(time)" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "hoje \(time)" }
        if calendar.isDateInTomorrow(date) { return "amanhã \(time)" }
        let day = localFormat(date, weekdayFormatter).replacingOccurrences(of: ".", with: "").lowercased()
        return "\(day) \(time)"
    }

    /// Same as `resetWords` as a sentence: "zera hoje 12:00" / "zerou 9:00".
    static func resetSentence(_ ms: Double, now: Date = Date()) -> String {
        let words = resetWords(ms, now: now)
        return words.hasPrefix("zerou") || words == "sem horário" ? words : "zera \(words)"
    }

    /// "lido agora", "lido há 3 h"; `stale` once the reading is older than 6 hours.
    static func readWords(_ ms: Double?, now: Date = Date()) -> (text: String, stale: Bool) {
        guard let ms, ms > 0 else { return ("ainda sem leitura", true) }
        let seconds = max(0, now.timeIntervalSince1970 - ms / 1000)
        let text: String
        switch seconds {
        case ..<120: text = "lido agora"
        case ..<3600: text = "lido há \(Int(seconds / 60)) min"
        case ..<86400: text = "lido há \(Int(seconds / 3600)) h"
        default:
            let days = Int(seconds / 86400)
            text = "lido há \(days) \(days == 1 ? "dia" : "dias")"
        }
        return (text, seconds > 6 * 3600)
    }

    // Reused formatters: "H:mm" gives "9:00", not "09:00". The time zone is set right before each use.
    nonisolated(unsafe) private static let hourMinuteFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "H:mm"
        return formatter
    }()

    nonisolated(unsafe) private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "EEE"
        return formatter
    }()

    /// Local time-zone pt-BR formatting with one of the reused formatters.
    private static func localFormat(_ date: Date, _ formatter: DateFormatter) -> String {
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    /// One-letter weekday (pt-BR) of a local-day start, e.g. "S", "T".
    static func weekdayInitial(_ ms: Double) -> String {
        let weekday = Calendar.current.component(.weekday, from: Date(timeIntervalSince1970: ms / 1000))
        return ["D", "S", "T", "Q", "Q", "S", "S"][(weekday - 1) % 7]
    }
}

/// How a window is doing against its pace, using the same rule as the desktop app.
struct PaceReading: Sendable {
    let usedPct: Int
    let pacePct: Int

    init(used: Double, pace: Double) {
        usedPct = UsageFormat.percent(used)
        pacePct = UsageFormat.percent(pace)
    }

    var diff: Int { pacePct - usedPct }
    var isOver: Bool { usedPct >= 10 && -diff > 3 }
    var headline: String { "\(isOver ? -diff : max(diff, 0))%" }
    var caption: String { isOver ? "acima do ritmo" : diff > 0 ? "de folga" : "no ritmo" }
    var pill: String { isOver ? "Pode acabar antes" : "Dá até zerar" }

    /// "20% de folga", "8% acima do ritmo", "no ritmo", "janela nova".
    var sentence: String {
        if isOver { return "\(-diff)% acima do ritmo" }
        if pacePct == 0 { return "janela nova" }
        return diff > 0 ? "\(diff)% de folga" : "no ritmo"
    }
}
