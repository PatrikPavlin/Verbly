import XCTest
@testable import Verbly

final class CleanupChunkerTests: XCTestCase {
    private typealias Piece = CleanupChunker.Piece

    func testShortTextIsOnePiece() {
        let text = "So I was thinking we could, uh, meet on Monday.\nThanks"
        XCTAssertEqual(CleanupChunker.split(text), [Piece(text: text, separator: "")])
    }

    func testLongTextSplitsBetweenSentences() {
        // The text from the user's test that came back barely cleaned (after Cleaner.basic).
        let text = "I was thinking that we could maybe move the team lunch to next week, because half of the people are away on Friday. Let's book the Italian place for 12, no wait for 1 o'clock, and I can send everyone a calendar invite tonight. Do you think we should also invite the new designers from the Berlin office?"
        let pieces = CleanupChunker.split(text)
        XCTAssertEqual(pieces, [
            Piece(text: "I was thinking that we could maybe move the team lunch to next week, because half of the people are away on Friday.", separator: " "),
            Piece(text: "Let's book the Italian place for 12, no wait for 1 o'clock, and I can send everyone a calendar invite tonight.", separator: " "),
            Piece(text: "Do you think we should also invite the new designers from the Berlin office?", separator: ""),
        ])
        XCTAssertEqual(CleanupChunker.join(pieces), text)
    }

    func testLineBreaksAreKeptAndNeverInsideAPiece() {
        let text = "Hi Marko,\nso I read the report you sent this morning and I think the numbers are right. The meeting is on Thursday at 11, in the small room. Please bring two copies of the plan, one for me and one for Ana. I would like to hear your thoughts before we decide what to buy.\nThanks, Patrik"
        let pieces = CleanupChunker.split(text)
        XCTAssertEqual(pieces.map(\.text), [
            "Hi Marko,",
            "so I read the report you sent this morning and I think the numbers are right. The meeting is on Thursday at 11, in the small room.",
            "Please bring two copies of the plan, one for me and one for Ana. I would like to hear your thoughts before we decide what to buy.",
            "Thanks, Patrik",
        ])
        XCTAssertEqual(pieces.map(\.separator), ["\n", " ", "\n", ""])
        XCTAssertEqual(CleanupChunker.join(pieces), text)
    }

    func testCorrectionStaysWithTheSentenceItCorrects() {
        let pieces = CleanupChunker.split("We meet on Monday. No, wait, on Tuesday. Bring the plan please.",
                                          target: 5, singleLimit: 5)
        XCTAssertEqual(pieces.map(\.text), ["We meet on Monday. No, wait, on Tuesday.", "Bring the plan please."])
    }

    func testVeryShortSentenceStaysWithTheOneBefore() {
        let pieces = CleanupChunker.split("One two three. Four five six seven. Okay. Eight nine ten eleven.",
                                          target: 4, singleLimit: 4)
        XCTAssertEqual(pieces.map(\.text), ["One two three.", "Four five six seven. Okay.", "Eight nine ten eleven."])
    }

    func testEmptyLinesBetweenParagraphsAreKept() {
        let text = "First line here.\n\nSecond paragraph is here."
        let pieces = CleanupChunker.split(text, target: 3, singleLimit: 3)
        XCTAssertEqual(pieces, [Piece(text: "First line here.", separator: "\n\n"),
                                Piece(text: "Second paragraph is here.", separator: "")])
        XCTAssertEqual(CleanupChunker.join(pieces), text)
    }

    func testDecimalsAndTitlesDoNotSplit() {
        let pieces = CleanupChunker.split("It costs 3.5 euros at the shop. Then we go home.", target: 2, singleLimit: 2)
        XCTAssertEqual(pieces.map(\.text), ["It costs 3.5 euros at the shop.", "Then we go home."])
    }

    func testTrailingLineBreaks() {
        XCTAssertEqual(CleanupChunker.trailingLineBreaks(of: "list\n"), "\n")
        XCTAssertEqual(CleanupChunker.trailingLineBreaks(of: "list"), "")
    }

    func testTimeLimitsGrowWithLength() {
        XCTAssertEqual(LLMCleaner.pieceTimeLimit(words: 0), 5)
        XCTAssertGreaterThan(LLMCleaner.pieceTimeLimit(words: 40), 8)
        XCTAssertLessThanOrEqual(LLMCleaner.totalTimeLimit(words: 2_000), 40)
    }
}
