import XCTest
@testable import Verbly

final class DictionaryTests: XCTestCase {
    private func entry(_ heard: String, _ replacement: String) -> DictionaryEntry {
        DictionaryEntry(heard: heard, replacement: replacement)
    }

    func testReplacesPhrasesInAnyCaseAndSpacing() {
        let entries = [entry("swift ui", "SwiftUI")]
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "I love swift ui"), "I love SwiftUI")
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "I love Swift  UI"), "I love SwiftUI")
    }

    func testWholeWordsOnly() {
        let entries = [entry("ai", "AI")]
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "she said ai"), "she said AI")
    }

    func testLongerPhrasesWin() {
        let entries = [entry("git hub", "GitHub"), entry("git hub actions", "GitHub Actions")]
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "use git hub actions"), "use GitHub Actions")
    }

    func testOnePassSoReplacementsAreNotReplacedAgain() {
        let entries = [entry("a", "b"), entry("b", "c")]
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "a b"), "b c")
    }

    func testEmptyReplacementDeletesTheWord() {
        let entries = [entry("like", "")]
        XCTAssertEqual(DictionaryEntry.apply(entries, to: "it is like, great"), "it is, great")
    }

    func testHintWordsAreUniqueAndInOrder() {
        let entries = [entry("swift ui", "SwiftUI"), entry("", "Patrik Pavlin"), entry("x", "swiftui"), entry("y", " ")]
        XCTAssertEqual(DictionaryEntry.hintWords(from: entries), ["SwiftUI", "Patrik Pavlin"])
    }
}
