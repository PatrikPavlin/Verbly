import XCTest
@testable import Verbly

final class EditGuardTests: XCTestCase {
    func testPlainEditIsKept() {
        XCTAssertEqual(EditGuard.accept("Hello, could you send the report?", for: "hey send the report"),
                       "Hello, could you send the report?")
    }

    func testNewWordsAreFine() {
        // Unlike AI cleanup, an edit may change every word (a translation).
        XCTAssertEqual(EditGuard.accept("¿Dónde está la estación?", for: "Where is the station?"),
                       "¿Dónde está la estación?")
    }

    func testEditsMayStartLikeAnAssistant() {
        // "more formal" can well start with "Certainly".
        XCTAssertEqual(EditGuard.accept("Certainly, I will attend.", for: "yeah I'll come"),
                       "Certainly, I will attend.")
    }

    func testRefusalsAreDropped() {
        XCTAssertNil(EditGuard.accept("I'm sorry, but I can't help with that.", for: "some text"))
        XCTAssertNil(EditGuard.accept("I cannot edit this text.", for: "some text"))
        XCTAssertNil(EditGuard.accept("   ", for: "some text"))
    }

    func testPreambleLineIsDropped() {
        XCTAssertEqual(EditGuard.accept("Sure! Here's a shorter version:\n\nRunning late, train delayed.",
                                        for: "I am going to be late because the train is delayed."),
                       "Running late, train delayed.")
        XCTAssertEqual(EditGuard.accept("Here is the revised text: Running late.", for: "I'm late."),
                       "Running late.")
    }

    func testListHeaderFromTheSelectionStays() {
        let original = "Shopping list:\nmilk, eggs"
        XCTAssertEqual(EditGuard.accept("Shopping list:\n- Milk\n- Eggs", for: original),
                       "Shopping list:\n- Milk\n- Eggs")
    }

    func testTagsQuotesFencesAndNotesAreStripped() {
        XCTAssertEqual(EditGuard.accept("<text>\nShort now.\n</text>", for: "long text here"), "Short now.")
        XCTAssertEqual(EditGuard.accept("\"Short now.\"", for: "long text here"), "Short now.")
        XCTAssertEqual(EditGuard.accept("```\n- Milk\n- Eggs\n```", for: "milk and eggs"), "- Milk\n- Eggs")
        XCTAssertEqual(EditGuard.accept("Dear team, the launch moves to May.\n\nNote: I made it more formal.",
                                        for: "hey all launch is in may now"),
                       "Dear team, the launch moves to May.")
        XCTAssertEqual(EditGuard.accept("New text.\n<instruction>make it shorter</instruction>", for: "Old text."),
                       "New text.")
    }

    func testQuotedSelectionKeepsItsQuotes() {
        XCTAssertEqual(EditGuard.accept("\"Hello there.\"", for: "\"hi there\""), "\"Hello there.\"")
    }

    func testSelectionEdgesAreKept() {
        // A selected line usually ends with its line break; the edit must not join the next line.
        XCTAssertEqual(EditGuard.accept("Short.", for: "A much longer line.\n"), "Short.\n")
        XCTAssertEqual(EditGuard.accept("Short.", for: "  indented line"), "  Short.")
        XCTAssertEqual(EditGuard.keepingEdges(of: "\n\n", around: "x"), "x")
    }

    func testPromptWrapsTextAndInstruction() {
        let turn = VoiceEdit.userTurn(text: "Hello", instruction: "make it formal")
        XCTAssertTrue(turn.contains("<text>\nHello\n</text>"))
        XCTAssertTrue(turn.contains("<instruction>make it formal</instruction>"))
        // The examples themselves must pass the guard unchanged.
        for example in VoiceEdit.examples {
            XCTAssertEqual(EditGuard.accept(example.edited, for: example.text), example.edited)
        }
    }
}

final class VoiceEditKeyTests: XCTestCase {
    func testDefaultIsRightCommand() {
        XCTAssertEqual(PushToTalkKey.editKey(savedID: nil, dictationKey: .rightOption), .rightCommand)
    }

    func testNeverTheDictationKey() {
        XCTAssertEqual(PushToTalkKey.editKey(savedID: nil, dictationKey: .rightCommand), .rightOption)
        XCTAssertEqual(PushToTalkKey.editKey(savedID: "fn", dictationKey: .fn), .rightCommand)
    }

    func testSavedChoiceWins() {
        XCTAssertEqual(PushToTalkKey.editKey(savedID: "rightControl", dictationKey: .rightOption), .rightControl)
        XCTAssertEqual(PushToTalkKey.editKey(savedID: "missing", dictationKey: .rightOption), .rightCommand)
    }
}
