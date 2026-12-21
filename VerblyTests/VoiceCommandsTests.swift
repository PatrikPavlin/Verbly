import XCTest
@testable import Verbly

final class VoiceCommandsTests: XCTestCase {
    private func text(_ input: String) -> String {
        VoiceCommands.apply(input).text
    }

    func testPunctuationAndLineBreaks() {
        XCTAssertEqual(text("Dear John, new line. Thanks comma. See you."), "Dear John,\nThanks, see you.")
        XCTAssertEqual(text("hello comma world"), "hello, world")
        XCTAssertEqual(text("First new paragraph second"), "First\n\nSecond")
    }

    func testQuotes() {
        XCTAssertEqual(text("He said open quote hello close quote"), "He said \"hello\"")
    }

    func testCommandWordsMeantLiterally() {
        XCTAssertEqual(text("It was a period of time"), "It was a period of time")
        XCTAssertEqual(text("Good karma."), "Good karma.")
    }

    func testScratchThat() {
        XCTAssertEqual(text("I'll be there at 5. Scratch that. I'll be there at 6."), "I'll be there at 6.")
    }

    func testPressEnterOnlyAtTheEnd() {
        let end = VoiceCommands.apply("Sounds good. Press enter.")
        XCTAssertEqual(end.text, "Sounds good.")
        XCTAssertTrue(end.pressEnter)

        let middle = VoiceCommands.apply("Type press enter to continue")
        XCTAssertEqual(middle.text, "Type press enter to continue")
        XCTAssertFalse(middle.pressEnter)
    }

    func testPlainTextIsUnchanged() {
        let plain = VoiceCommands.apply("Nothing to change here.")
        XCTAssertEqual(plain, VoiceCommands.Result(text: "Nothing to change here.", pressEnter: false))
    }
}
