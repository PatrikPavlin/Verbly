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

    func testRemovesYouKnowBetweenCommas() {
        XCTAssertEqual(Cleaner.basic("move it to next week, you know, because half are away"),
                       "Move it to next week, because half are away")
        XCTAssertEqual(Cleaner.basic("That was the end, you know."), "That was the end.")
        XCTAssertEqual(Cleaner.basic("Do you know, John?"), "Do you know, John?")
        XCTAssertEqual(Cleaner.basic("if you know the way, tell me"), "If you know the way, tell me")
    }

    func testRemovesSoAtTheStart() {
        XCTAssertEqual(Cleaner.basic("So, I was thinking"), "I was thinking")
        XCTAssertEqual(Cleaner.basic("You know, it works"), "It works")
        XCTAssertEqual(Cleaner.basic("So I think"), "So I think")
    }

    func testEmptyInput() {
        XCTAssertEqual(Cleaner.basic(""), "")
        XCTAssertEqual(Cleaner.basic("   "), "")
    }
}
