import AppKit
import XCTest
@testable import Verbly

final class ShareCardTests: XCTestCase {
    /// Words on each of the last days, today last.
    private func stats(_ words: [Int], wordsPerMinute: Double = 150) -> DictationStats {
        var stats = DictationStats()
        for (index, count) in words.enumerated() where count > 0 {
            let date = Calendar.current.date(byAdding: .day, value: index - words.count + 1, to: Date())!
            stats.add(words: count, speaking: Double(count) / wordsPerMinute * 60, waiting: 1,
                      appID: "com.example.secret", appName: "Secret App", at: date)
        }
        return stats
    }

    func testTimeSavedIsTheHeadline() {
        let card = ShareCardContent(stats: stats([1500, 1500, 1500]), range: .week, typingSpeed: 50)
        XCTAssertEqual(card.headline, "59 min") // 90 min of typing, 30 min of speaking, 3 s of waiting
        XCTAssertEqual(card.facts.map(\.value), ["4,500", "150", "3 days"])
        XCTAssertTrue(card.post.contains("saved me 59 min in the last 7 days"))
        XCTAssertEqual(card.bars.count, 7)
    }

    func testWordsAreTheHeadlineAtFirst() {
        let card = ShareCardContent(stats: stats([20]), range: .all, typingSpeed: 50)
        XCTAssertEqual(card.headline, "20")
        XCTAssertEqual(card.facts.map(\.label), ["words a minute", "dictation"]) // one day is no streak yet
    }

    func testNoAppNames() {
        let card = ShareCardContent(stats: stats([1500]), range: .month, typingSpeed: 50)
        XCTAssertFalse(String(describing: card).contains("Secret"))
    }

    @MainActor
    func testPostLinks() throws {
        let card = ShareCardContent(stats: stats([1500]), range: .month, typingSpeed: 50)
        for site in [ShareCardExport.Site.x, .reddit] {
            let url = try XCTUnwrap(site.postURL(for: card))
            let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertTrue(items.contains { $0.value == card.post })
        }
    }

    /// The picture has the right size. It is kept with the test results, to look at.
    @MainActor
    func testPicture() throws {
        let words = [0, 120, 340, 210, 0, 0, 480, 390, 520, 300, 150, 0, 620, 700, 410,
                     380, 90, 0, 560, 810, 640, 720, 430, 120, 300, 690, 880, 760, 540, 910]
        for (name, range) in [("month", DictationStats.Range.month), ("week", .week)] {
            let card = ShareCardContent(stats: stats(words.map { $0 * 2 }), range: range, typingSpeed: 50)
            let png = try XCTUnwrap(ShareCardExport.png(card))
            let image = try XCTUnwrap(NSBitmapImageRep(data: png))
            XCTAssertEqual(image.pixelsWide, 2400)
            XCTAssertEqual(image.pixelsHigh, 1350)

            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            attachment.name = "share-card-\(name).png"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}

final class StatsStoreTests: XCTestCase {
    private var folder = URL.temporaryDirectory

    override func setUp() {
        folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    @MainActor
    func testSavesNumbersAndNotTheText() throws {
        let file = folder.appending(path: "stats.json")
        let store = StatsStore(file: file)
        store.record("My secret plan is ready", speaking: 2, waiting: 1, appID: "com.apple.Notes", appName: "Notes")
        XCTAssertNil(store.saveError)
        XCTAssertEqual(StatsStore(file: file).stats, store.stats)
        XCTAssertEqual(store.stats.summary(.week).words, 5)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("secret"))

        store.reset()
        XCTAssertTrue(StatsStore(file: file).stats.isEmpty)
    }

    @MainActor
    func testDamagedFileIsSetAside() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "stats.json")
        try Data("not json".utf8).write(to: file)
        XCTAssertTrue(StatsStore(file: file).stats.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appending(path: "stats.damaged.json").path))
    }
}
