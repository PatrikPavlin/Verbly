import XCTest
@testable import Verbly

final class CleanerTests: XCTestCase {
    func testRemovesFillerWordsWithTheirComma() {
        XCTAssertEqual(Cleaner.basic("I, uh, think so."), "I think so.")
        XCTAssertEqual(Cleaner.basic("Um, so"), "So")
        XCTAssertEqual(Cleaner.basic("um, hello there"), "Hello there")
    }

    func testRemovesWhisperTokensAndTags() {
        XCTAssertEqual(Cleaner.basic("<|en|> hello [BLANK_AUDIO] world"), "Hello world")
        XCTAssertEqual(Cleaner.basic("[BLANK_AUDIO]"), "")
        XCTAssertEqual(Cleaner.basic("(music)"), "")
    }

    func testTidiesSpacesAndPunctuation() {
        XCTAssertEqual(Cleaner.basic("hello , world ."), "Hello, world.")
        XCTAssertEqual(Cleaner.basic("  two   spaces  "), "Two spaces")
    }

    func testEmptyInput() {
        XCTAssertEqual(Cleaner.basic(""), "")
        XCTAssertEqual(Cleaner.basic("   "), "")
    }
}
