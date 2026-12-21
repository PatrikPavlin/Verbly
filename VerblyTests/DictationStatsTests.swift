import XCTest
@testable import Verbly

final class DictationStatsTests: XCTestCase {
    private var calendar = Calendar(identifier: .gregorian)
    private var now = Date()

    override func setUp() {
        calendar.timeZone = TimeZone(identifier: "Europe/Ljubljana")!
        now = date(2026, 12, 21, hour: 15)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func stats(on dates: [Date], words: Int = 10) -> DictationStats {
        var stats = DictationStats()
        for date in dates { stats.add(words: words, speaking: 4, waiting: 1, at: date, calendar: calendar) }
        return stats
    }

    func testWordCount() {
        XCTAssertEqual(DictationStats.wordCount("Hello, this is a test."), 5)
        XCTAssertEqual(DictationStats.wordCount("Don't wait.\n\nIt's 3 o'clock"), 5)
        XCTAssertEqual(DictationStats.wordCount("\n"), 0)
        XCTAssertEqual(DictationStats.wordCount(""), 0)
        XCTAssertGreaterThan(DictationStats.wordCount("明日はパンを買いに行きます"), 1)
    }

    func testTimeSaved() {
        var stats = DictationStats()
        // 300 words: 6 minutes of typing at 50 words a minute, 2 minutes of speaking.
        stats.add(words: 300, speaking: 120, waiting: 6, at: now, calendar: calendar)
        let sum = stats.summary(.week, now: now, calendar: calendar)
        XCTAssertEqual(sum.secondsSaved(typingSpeed: 50), 360 - 126)
        XCTAssertEqual(sum.speakingSpeed, 150)
        // Someone who types faster than they speak saves nothing, not less than nothing.
        XCTAssertEqual(sum.secondsSaved(typingSpeed: 200), 0)
    }

    func testOnlyTextWithWordsCounts() {
        var stats = DictationStats()
        stats.add(words: 0, speaking: 3, waiting: 1, at: now, calendar: calendar)
        XCTAssertTrue(stats.isEmpty)
    }

    func testRanges() {
        let stats = stats(on: [now, date(2026, 12, 15), date(2026, 12, 14), date(2026, 11, 22), date(2026, 11, 21), date(2025, 3, 1)])
        XCTAssertEqual(stats.summary(.week, now: now, calendar: calendar).dictations, 2)
        XCTAssertEqual(stats.summary(.month, now: now, calendar: calendar).dictations, 4)
        XCTAssertEqual(stats.summary(.all, now: now, calendar: calendar).dictations, 6)
    }

    func testTopApps() {
        var stats = DictationStats()
        stats.add(words: 5, speaking: 2, waiting: 1, appID: "a", appName: "Mail", at: now, calendar: calendar)
        stats.add(words: 20, speaking: 8, waiting: 1, appID: "b", appName: "Notes", at: now, calendar: calendar)
        stats.add(words: 5, speaking: 2, waiting: 1, appID: "c", appName: "Chat", at: now, calendar: calendar)
        stats.add(words: 7, speaking: 2, waiting: 1, at: now, calendar: calendar) // app unknown
        let sum = stats.summary(.week, now: now, calendar: calendar)
        XCTAssertEqual(sum.apps.map(\.name), ["Notes", "Chat", "Mail"])
        XCTAssertEqual(sum.words, 37)
    }

    func testBars() {
        let few = stats(on: [now, date(2026, 12, 20)])
        XCTAssertEqual(few.bars(.week, now: now, calendar: calendar).map(\.words), [0, 0, 0, 0, 0, 10, 10])
        XCTAssertEqual(few.bars(.month, now: now, calendar: calendar).count, 30)
        XCTAssertEqual(few.bars(.all, now: now, calendar: calendar).count, 30)

        // Over a year of days still fits in 30 bars, and no word is lost.
        let many = stats(on: [now, date(2026, 6, 1), date(2025, 9, 1)])
        let bars = many.bars(.all, now: now, calendar: calendar)
        XCTAssertLessThanOrEqual(bars.count, 30)
        XCTAssertEqual(bars.reduce(0) { $0 + $1.words }, 30)
        XCTAssertEqual(DictationStats.key(for: bars.first!.start, calendar: calendar), "2025-09-01")
        XCTAssertEqual(DictationStats.key(for: bars.last!.end, calendar: calendar), "2026-12-21")
    }

    func testStreaks() {
        XCTAssertEqual(DictationStats().currentStreak(now: now, calendar: calendar), 0)

        let upToToday = stats(on: [now, date(2026, 12, 20), date(2026, 12, 19), date(2026, 12, 17)])
        XCTAssertEqual(upToToday.currentStreak(now: now, calendar: calendar), 3)

        // Nothing yet today: yesterday's streak still stands. After a missed day it is gone.
        let upToYesterday = stats(on: [date(2026, 12, 20), date(2026, 12, 19)])
        XCTAssertEqual(upToYesterday.currentStreak(now: now, calendar: calendar), 2)
        XCTAssertEqual(stats(on: [date(2026, 12, 19)]).currentStreak(now: now, calendar: calendar), 0)

        let older = stats(on: [now] + (1...5).map { date(2026, 10, 22 + $0) }) // across the clock change on Oct 25
        XCTAssertEqual(older.longestStreak(calendar: calendar), 5)
        XCTAssertEqual(older.currentStreak(now: now, calendar: calendar), 1)
    }

    /// Late in the evening is still the same day where you are, whatever day it is in UTC.
    func testDaysAreLocal() {
        XCTAssertEqual(DictationStats.key(for: date(2026, 12, 21, hour: 0), calendar: calendar), "2026-12-21")
        XCTAssertEqual(DictationStats.key(for: date(2026, 12, 21, hour: 23), calendar: calendar), "2026-12-21")
    }

    func testFormats() {
        XCTAssertEqual(DictationStats.format(12480), "12,480")
        XCTAssertEqual(DictationStats.format(seconds: 45), "45 sec")
        XCTAssertEqual(DictationStats.format(seconds: 12 * 60 + 50), "12 min")
        XCTAssertEqual(DictationStats.format(seconds: 3 * 3600), "3 h")
        XCTAssertEqual(DictationStats.format(seconds: 3 * 3600 + 24 * 60), "3 h 24 min")
        XCTAssertEqual(DictationStats.format(seconds: 1234 * 3600), "1,234 h")
        XCTAssertEqual(DictationStats.days(1), "1 day")
        XCTAssertEqual(DictationStats.days(12), "12 days")
    }

    func testSavedAndReadBack() throws {
        let stats = stats(on: [now, date(2026, 12, 20)])
        let data = try JSONEncoder().encode(stats)
        XCTAssertEqual(try JSONDecoder().decode(DictationStats.self, from: data), stats)
    }
}
