import XCTest
@testable import Verbly

final class CleanupGuardTests: XCTestCase {
    func testPromptExamplesPass() {
        for example in LLMCleaner.examples {
            XCTAssertEqual(CleanupGuard.accept(example.cleaned, for: example.transcript), example.cleaned,
                           example.transcript)
        }
    }

    func testFillersAndCorrectionsMayGo() {
        let input = "um so basically I was like thinking that uh we could you know actually meet on Monday, no wait, on Wednesday instead"
        let output = "I was thinking we could meet on Wednesday instead."
        XCTAssertEqual(CleanupGuard.accept(output, for: input), output)
    }

    func testNumbersMayBecomeDigits() {
        let input = "the order was twenty three boxes at one hundred fifty dollars each, so about three thousand four hundred fifty dollars in total"
        let output = "The order was 23 boxes at $150 each, so about $3,450 in total."
        XCTAssertEqual(CleanupGuard.accept(output, for: input), output)
    }

    func testDroppedSentencesAreRejected() {
        // A real case: the model kept only the middle of a short letter.
        let input = """
            Hi Marko,
            I read the report you sent this morning and I think the numbers are right. \
            The meeting is on Thursday at 11, in the small room. Please bring two copies of \
            the plan, one for me and one for Ana. I would like to hear your thoughts before we decide what to buy.
            Thanks, Patrik
            """
        let output = "Please bring two copies of the plan, one for me and one for Anna. I would like to hear your thoughts before we decide what to buy."
        XCTAssertNil(CleanupGuard.accept(output, for: input))
    }

    func testFullCleanupOfTheSameLetterPasses() {
        let input = "Hi Marko,\nso um I read the report you sent this morning and I think the numbers are right.\nThanks, Patrik"
        let output = "Hi Marko,\nI read the report you sent this morning, and I think the numbers are right.\nThanks, Patrik"
        XCTAssertEqual(CleanupGuard.accept(output, for: input), output)
    }

    func testRejectionsSayWhy() {
        XCTAssertEqual(CleanupGuard.check("Paris.", for: "what is the capital of France"),
                       .rejected("too short (1 words for 6)"))
        XCTAssertEqual(CleanupGuard.check("Sure! What is the capital of France?", for: "what is the capital of France?"),
                       .rejected("starts like an assistant (\"sure\")"))
        XCTAssertEqual(CleanupGuard.check("The capital is Paris.", for: "what is the capital of France?"),
                       .rejected("question mark lost"))
    }

    func testSmallAddedWordsAreFine() {
        // From the first real-model test run: thrown away for "new words: thank, you".
        XCTAssertEqual(CleanupGuard.accept("Thank you for the notes from yesterday.",
                                           for: "thanks for the, the notes from yesterday."),
                       "Thank you for the notes from yesterday.")
        XCTAssertEqual(CleanupGuard.accept("I'm going to be 10 minutes late.", for: "I'm gonna be 10 minutes late."),
                       "I'm going to be 10 minutes late.")
    }

    func testTidyKeepsTheQuestionMarkAtTheEnd() {
        let input = "Also, we still need to pay the electricity bill, so can you remind me on Friday?"
        let output = CleanupGuard.tidy("Also, we still need to pay the electricity bill, so can you remind me on Friday.", for: input)
        XCTAssertEqual(output, input)
        XCTAssertEqual(CleanupGuard.accept(output, for: input), input)
    }

    func testAnAnswerToAQuestionIsStillRejected() {
        let input = "what is the capital of France?"
        let tidied = CleanupGuard.tidy("The capital of France is Paris.", for: input)
        XCTAssertNil(CleanupGuard.accept(tidied, for: input))
    }

    func testALeftOutPhraseIsRejected() {
        // From the 60 second voice test: the model left out "so we can walk everywhere".
        let input = "The hotel is booked for five nights and it's right next to the old town, so we can walk everywhere."
        XCTAssertEqual(CleanupGuard.check("The hotel is booked for five nights and it's right next to the old town.", for: input),
                       .rejected("left out: walk, everywhere"))
    }

    func testWordsBeforeACorrectionMayGo() {
        let input = "Send the invoice to Peter. No, wait, send it to Maja, she handles the payments now."
        let output = "Send the invoice to Maja, she handles the payments now."
        XCTAssertEqual(CleanupGuard.accept(output, for: input), output)
        let input2 = "We go live on Monday, no, sorry, on Wednesday, because the payment page has bugs."
        let output2 = "We go live on Wednesday, because the payment page has bugs."
        XCTAssertEqual(CleanupGuard.accept(output2, for: input2), output2)
    }
}
