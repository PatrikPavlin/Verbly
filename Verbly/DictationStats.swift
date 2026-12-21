import Foundation

/// How much you dictated, per day: the numbers behind Settings > Stats and the share card.
///
/// Only counts are kept, never what you said: words, dictations, seconds, and words per app.
/// Pure Foundation, so it can be tested without the app. `StatsStore` saves it to disk.
struct DictationStats: Codable, Equatable {
    struct Day: Codable, Equatable {
        var words = 0
        var dictations = 0
        /// Seconds with the key held (or hands-free), so with the pauses you made.
        var speaking: Double = 0
        /// Seconds from letting go of the key until the text was typed.
        var waiting: Double = 0
        /// Words per app, by bundle ID.
        var apps: [String: Int] = [:]
    }

    /// By day, as "2026-12-21" in the time zone you were in.
    private(set) var days: [String: Day] = [:]
    /// The name of each app when you last dictated into it, for when it is no longer installed.
    private(set) var appNames: [String: String] = [:]

    var isEmpty: Bool { days.isEmpty }

    /// Adds one finished dictation. Text without a word in it (only a line break) does not count.
    mutating func add(words: Int, speaking: Double, waiting: Double,
                      appID: String = "", appName: String? = nil,
                      at date: Date = Date(), calendar: Calendar = .current) {
        guard words > 0 else { return }
        var day = days[Self.key(for: date, calendar: calendar)] ?? Day()
        day.words += words
        day.dictations += 1
        day.speaking += max(0, speaking)
        day.waiting += max(0, waiting)
        if !appID.isEmpty {
            day.apps[appID, default: 0] += words
            if let appName, !appName.isEmpty { appNames[appID] = appName }
        }
        days[Self.key(for: date, calendar: calendar)] = day
    }

    /// Counts words the way macOS does, so it also works for languages without spaces
    /// (translate mode can type Japanese or Thai).
    static func wordCount(_ text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }

    // MARK: Time saved

    /// The default typing speed. People who took part in a large study of everyday typing
    /// (Aalto University and Cambridge, 2018, 168,000 people) averaged 52 words a minute.
    static let defaultTypingSpeed = 50
    static let typingSpeeds = [30, 40, 50, 60, 70, 80, 100]

    // MARK: Ranges

    enum Range: String, CaseIterable, Identifiable {
        case week, month, all

        var id: String { rawValue }

        /// nil = since the first dictation.
        var dayCount: Int? {
            switch self {
            case .week:  return 7
            case .month: return 30
            case .all:   return nil
            }
        }

        var title: String {
            switch self {
            case .week:  return "Last 7 days"
            case .month: return "Last 30 days"
            case .all:   return "All time"
            }
        }
    }

    /// The numbers of one range added up.
    struct Summary: Equatable {
        var words = 0
        var dictations = 0
        var speaking: Double = 0
        var waiting: Double = 0
        /// Most words first.
        var apps: [AppCount] = []

        /// Seconds saved: typing the same words at `typingSpeed`, minus speaking and waiting.
        func secondsSaved(typingSpeed: Int) -> Double {
            guard typingSpeed > 0 else { return 0 }
            return max(0, Double(words) / Double(typingSpeed) * 60 - speaking - waiting)
        }

        /// Words a minute while speaking, or nil with too little to go on.
        var speakingSpeed: Int? {
            guard speaking >= 5 else { return nil }
            return Int((Double(words) / speaking * 60).rounded())
        }
    }

    struct AppCount: Equatable, Identifiable {
        let id: String
        let name: String
        let words: Int
    }

    func summary(_ range: Range, now: Date = Date(), calendar: Calendar = .current) -> Summary {
        var sum = Summary()
        var apps: [String: Int] = [:]
        for day in rangeDays(range, now: now, calendar: calendar).compactMap({ days[$0.key] }) {
            sum.words += day.words
            sum.dictations += day.dictations
            sum.speaking += day.speaking
            sum.waiting += day.waiting
            apps.merge(day.apps, uniquingKeysWith: +)
        }
        sum.apps = apps
            .map { AppCount(id: $0.key, name: appNames[$0.key] ?? $0.key, words: $0.value) }
            .sorted { ($1.words, $0.name) < ($0.words, $1.name) }
        return sum
    }

    // MARK: Chart

    /// One bar: a day, or a few days next to each other when the range is long.
    struct Bar: Equatable, Identifiable {
        let start: Date
        let end: Date
        let words: Int
        var id: Date { start }
    }

    /// The words of a range as at most 30 bars, oldest first. "All time" shows at least
    /// the last 30 days, and puts more days into each bar as time goes on.
    func bars(_ range: Range, now: Date = Date(), calendar: Calendar = .current) -> [Bar] {
        let all = rangeDays(range, now: now, calendar: calendar)
        let perBar = max(1, Int((Double(all.count) / 30).rounded(.up)))
        // Grouped from today backwards, so the newest bar is always a full one.
        return stride(from: all.count, to: 0, by: -perBar).map { end in
            let group = all[max(0, end - perBar)..<end]
            return Bar(start: group.first!.date, end: group.last!.date,
                       words: group.reduce(0) { $0 + (days[$1.key]?.words ?? 0) })
        }.reversed()
    }

    // MARK: Streak

    /// Days in a row with a dictation, up to today. Until you dictate today, yesterday's
    /// streak still stands.
    func currentStreak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        func dictated(_ daysAgo: Int) -> Bool {
            guard let date = Self.day(daysAgo, before: now, calendar: calendar) else { return false }
            return days[Self.key(for: date, calendar: calendar)] != nil
        }
        let start = dictated(0) ? 0 : 1
        var length = 0
        while dictated(start + length) { length += 1 }
        return length
    }

    func longestStreak(calendar: Calendar = .current) -> Int {
        var longest = 0, length = 0
        var previous: Date?
        for date in days.keys.compactMap({ Self.date(for: $0, calendar: calendar) }).sorted() {
            if let previous, calendar.dateComponents([.day], from: previous, to: date).day == 1 {
                length += 1
            } else {
                length = 1
            }
            longest = max(longest, length)
            previous = date
        }
        return longest
    }

    // MARK: Days

    /// Every day of a range, oldest first, with or without dictations.
    private func rangeDays(_ range: Range, now: Date, calendar: Calendar) -> [(key: String, date: Date)] {
        var count = range.dayCount ?? 30
        if range == .all, let first = days.keys.min().flatMap({ Self.date(for: $0, calendar: calendar) }),
           let today = Self.day(0, before: now, calendar: calendar),
           let age = calendar.dateComponents([.day], from: first, to: today).day {
            count = max(count, age + 1)
        }
        return (0..<count).reversed().compactMap { daysAgo in
            Self.day(daysAgo, before: now, calendar: calendar).map { (Self.key(for: $0, calendar: calendar), $0) }
        }
    }

    /// Noon of a day, because midnight does not exist everywhere on days the clocks change.
    private static func day(_ daysAgo: Int, before now: Date, calendar: Calendar) -> Date? {
        let parts = gregorian(calendar).dateComponents([.year, .month, .day], from: now)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return gregorian(calendar).date(from: DateComponents(year: year, month: month, day: day - daysAgo, hour: 12))
    }

    static func key(for date: Date, calendar: Calendar) -> String {
        let parts = gregorian(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func date(for key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian(calendar).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// The keys are always in the Gregorian calendar, whatever calendar the Mac is set to.
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }
}

// MARK: Words for the numbers

extension DictationStats {
    /// Verbly is in English, so numbers are written the English way ("12,480") on every Mac.
    /// Otherwise the share card could say "12.480 words".
    static let locale = Locale(identifier: "en_US")

    static func format(_ number: Int) -> String {
        number.formatted(.number.locale(locale))
    }

    /// "45 sec", "12 min", "3 h 24 min", "128 h"
    static func format(seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        switch minutes {
        case ..<1:       return "\(max(0, Int(seconds))) sec"
        case ..<60:      return "\(minutes) min"
        case ..<(100 * 60):
            return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
        default:         return "\(format(minutes / 60)) h"
        }
    }

    static func days(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(format(count)) days"
    }
}
