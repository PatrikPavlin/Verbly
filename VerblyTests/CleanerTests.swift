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

    func testFillersBetweenCommasKeepTheRightComma() {
        XCTAssertEqual(Cleaner.basic("I went through them and, you know, most of it looks good"),
                       "I went through them and most of it looks good")
        XCTAssertEqual(Cleaner.basic("It is a bit too tight, like, we would need two more weeks"),
                       "It is a bit too tight, we would need two more weeks")
        XCTAssertEqual(Cleaner.basic("It's been, like, really cold"), "It's been really cold")
        XCTAssertEqual(Cleaner.basic("so we have, like, 20,500 left."), "So we have 20,500 left.")
        XCTAssertEqual(Cleaner.basic("I really like the new design, it looks like a magazine cover."),
                       "I really like the new design, it looks like a magazine cover.")
    }

    func testRemovesSmallWordsSaidTwice() {
        XCTAssertEqual(Cleaner.basic("What time does the, uh, the train leave?"), "What time does the train leave?")
        XCTAssertEqual(Cleaner.basic("we still need to pay the, the electricity bill"),
                       "We still need to pay the electricity bill")
        XCTAssertEqual(Cleaner.basic("I, I think so"), "I think so")
        XCTAssertEqual(Cleaner.basic("I know that that is true and he had had enough"),
                       "I know that that is true and he had had enough")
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
