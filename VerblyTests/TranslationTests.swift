import XCTest
@testable import Verbly

final class TranslationTests: XCTestCase {
    func testLanguageList() {
        let codes = Translation.languages.map(\.code)
        XCTAssertEqual(Set(codes).count, codes.count, "a language is listed twice")
        XCTAssertEqual(codes.first, "en")
        XCTAssertEqual(Translation.language(code: "sl")?.name, "Slovene")
        XCTAssertEqual(Translation.language(code: "es")?.name, "Spanish")
        XCTAssertNil(Translation.language(code: Translation.sameLanguage))
        XCTAssertNil(Translation.language(code: Translation.autoDetect))
        // ISO 639-1: two lowercase letters, which Whisper and TranslateGemma both expect.
        for code in codes {
            XCTAssertNotNil(code.range(of: "^[a-z]{2}$", options: .regularExpression), code)
        }
    }

    func testEnglishModelsHearOnlyEnglish() {
        XCTAssertFalse(Translation.canHear(spoken: Translation.autoDetect, model: .base))
        XCTAssertFalse(Translation.canHear(spoken: "sl", model: .small))
        XCTAssertTrue(Translation.canHear(spoken: "en", model: .base))
        XCTAssertTrue(Translation.canHear(spoken: Translation.autoDetect, model: .large))
        XCTAssertTrue(Translation.canHear(spoken: "sl", model: .largeTurbo))
    }

    func testWhenToTranslate() {
        XCTAssertTrue(Translation.needsTranslation(heard: "sl", target: "en"))
        XCTAssertTrue(Translation.needsTranslation(heard: "en", target: "es"))
        // Speaking the target language, or "Same language": nothing to translate.
        XCTAssertFalse(Translation.needsTranslation(heard: "es", target: "es"))
        XCTAssertFalse(Translation.needsTranslation(heard: "sl", target: Translation.sameLanguage))
        XCTAssertFalse(Translation.translates(target: Translation.sameLanguage))
        XCTAssertTrue(Translation.translates(target: "en"))
    }

    func testStepsGoThroughEnglish() {
        func describe(_ steps: [(from: String, to: String)]) -> [String] { steps.map { "\($0.from)>\($0.to)" } }
        XCTAssertEqual(describe(Translation.steps(from: "sl", to: "en")), ["sl>en"])
        XCTAssertEqual(describe(Translation.steps(from: "en", to: "es")), ["en>es"])
        XCTAssertEqual(describe(Translation.steps(from: "sl", to: "es")), ["sl>en", "en>es"])
        XCTAssertEqual(describe(Translation.steps(from: "es", to: "es")), [])
    }

    func testInstructionForTheCleanupModel() {
        XCTAssertEqual(Translation.instruction(from: "sl", to: "es"), "translate from Slovene to Spanish")
        // A detected language that is not in the list is left out.
        XCTAssertEqual(Translation.instruction(from: "bs", to: "en"), "translate to English")
        XCTAssertEqual(Translation.instruction(from: nil, to: "de"), "translate to German")
    }

    func testAcceptKeepsPlainTranslations() {
        XCTAssertEqual(Translation.accept("  ¿Dónde está la estación?\n", for: "Kje je postaja?"),
                       "¿Dónde está la estación?")
        // An apology is a translation here, not a refusal (EditGuard would drop it).
        XCTAssertEqual(Translation.accept("I'm sorry, I can't come today.", for: "Žal mi je, danes ne morem priti."),
                       "I'm sorry, I can't come today.")
        XCTAssertNil(Translation.accept("  \n ", for: "Hola"))
    }

    func testAcceptStripsWrapping() {
        XCTAssertEqual(Translation.accept("Here is the translation:\nSee you tomorrow.", for: "Se vidimo jutri."),
                       "See you tomorrow.")
        XCTAssertEqual(Translation.accept("Spanish translation:\n\nHasta mañana.", for: "See you tomorrow."),
                       "Hasta mañana.")
        XCTAssertEqual(Translation.accept("\"Hasta mañana.\"", for: "See you tomorrow."), "Hasta mañana.")
        XCTAssertEqual(Translation.accept("„Bis morgen.“", for: "See you tomorrow."), "Bis morgen.")
        XCTAssertEqual(Translation.accept("<text>\nHasta mañana.\n</text>", for: "See you tomorrow."), "Hasta mañana.")
        // Quotes that were in what you said stay.
        XCTAssertEqual(Translation.accept("\"Hasta mañana\", dijo.", for: "\"See you tomorrow\", he said."),
                       "\"Hasta mañana\", dijo.")
        // A first line that merely ends with a colon is part of the text.
        XCTAssertEqual(Translation.accept("Lista de compras:\n- Leche", for: "Shopping list:\n- Milk"),
                       "Lista de compras:\n- Leche")
    }

    func testTranslatorIDs() {
        XCTAssertEqual(Translator.with(id: "translateGemma"), .translateGemma)
        XCTAssertEqual(Translator.with(id: "cleanupModel"), .cleanupModel)
        XCTAssertNil(Translator.with(id: nil))
        XCTAssertEqual(Translator.default, .translateGemma)
    }

    /// TranslateGemma never shows up as an AI cleanup choice.
    func testTranslateGemmaIsNotACleanupModel() {
        XCTAssertTrue(CleanupModel.translateGemma.isTranslator)
        XCTAssertFalse(CleanupModel.all.contains(.translateGemma))
        XCTAssertTrue(CleanupModel.all.allSatisfy { !$0.isTranslator })
        XCTAssertEqual(CleanupModel.translateGemma.repoID, "mlx-community/translategemma-4b-it-4bit")
    }

    func testOnlyLargeModelsAreMultilingual() {
        XCTAssertFalse(WhisperModel.base.multilingual)
        XCTAssertFalse(WhisperModel.small.multilingual)
        XCTAssertTrue(WhisperModel.large.multilingual)
        XCTAssertTrue(WhisperModel.largeTurbo.multilingual)
    }
}

final class TranslateKeyTests: XCTestCase {
    func testDefaultIsRightControl() {
        XCTAssertEqual(PushToTalkKey.translateKey(savedID: nil, taken: [.rightOption, .rightCommand]), .rightControl)
    }

    func testSavedKeyIsKept() {
        XCTAssertEqual(PushToTalkKey.translateKey(savedID: "fn", taken: [.rightOption, .rightCommand]), .fn)
    }

    func testNeverTheSameAsAnotherKey() {
        // Right Control dictates: the first free key instead.
        XCTAssertEqual(PushToTalkKey.translateKey(savedID: nil, taken: [.rightControl, .rightCommand]), .rightOption)
        XCTAssertEqual(PushToTalkKey.translateKey(savedID: "rightOption", taken: [.rightOption, .rightControl]),
                       .rightCommand)
    }
}
