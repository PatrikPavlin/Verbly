import Foundation

/// A language Verbly can hear and type. `code` is ISO 639-1, which Whisper and
/// TranslateGemma both use ("sl" is Slovene, "es" Spanish).
struct Language: Identifiable, Equatable, Sendable {
    let code: String
    let name: String
    var id: String { code }
}

/// Which model translates, picked in Settings > Translate.
enum Translator: String, CaseIterable, Identifiable {
    /// Google's translation model (TranslateGemma 4B). Its own download, loaded only while
    /// translation is on.
    case translateGemma
    /// The AI cleanup model (Fast or Better), through voice edit's prompt. No extra
    /// download, but small general models translate much worse.
    case cleanupModel

    var id: String { rawValue }
    static let `default` = Translator.translateGemma

    static func with(id: String?) -> Translator? {
        Translator(rawValue: id ?? "")
    }

    var title: String {
        switch self {
        case .translateGemma: return "TranslateGemma 4B"
        case .cleanupModel:   return "AI cleanup model"
        }
    }
}

/// Translate mode: hold the translate key, speak in one language, and Verbly types the
/// text in another. All on the Mac.
///
/// 1. Whisper writes down what you said, in the language you said it (it detects it, or
///    you pick it in Settings). The Large v3 models know about 100 languages; the English
///    models (Base, Small) only know English.
/// 2. A language model translates the text into the language you picked, unless you
///    already spoke that language.
///
/// Whisper has its own "translate to English" task, but both Large models in Verbly are
/// Large v3 Turbo, which was not trained for it (it returns the original language), so
/// the translation is always step 2.
///
/// Normal dictation does not use any of this: it has its own key and its own code path.
/// The flow is in DictationController, the model calls in Transcriber and LLMCleaner.
enum Translation {
    static let english = Language(code: "en", name: "English")

    /// English first, then by name. Each is a language Whisper hears and TranslateGemma
    /// was trained to translate.
    static let languages: [Language] = [english] + [
        Language(code: "ar", name: "Arabic"),
        Language(code: "bg", name: "Bulgarian"),
        Language(code: "zh", name: "Chinese"),
        Language(code: "hr", name: "Croatian"),
        Language(code: "cs", name: "Czech"),
        Language(code: "da", name: "Danish"),
        Language(code: "nl", name: "Dutch"),
        Language(code: "fi", name: "Finnish"),
        Language(code: "fr", name: "French"),
        Language(code: "de", name: "German"),
        Language(code: "el", name: "Greek"),
        Language(code: "hi", name: "Hindi"),
        Language(code: "hu", name: "Hungarian"),
        Language(code: "id", name: "Indonesian"),
        Language(code: "it", name: "Italian"),
        Language(code: "ja", name: "Japanese"),
        Language(code: "ko", name: "Korean"),
        Language(code: "pl", name: "Polish"),
        Language(code: "pt", name: "Portuguese"),
        Language(code: "ro", name: "Romanian"),
        Language(code: "ru", name: "Russian"),
        Language(code: "sr", name: "Serbian"),
        Language(code: "sk", name: "Slovak"),
        Language(code: "sl", name: "Slovene"),
        Language(code: "es", name: "Spanish"),
        Language(code: "sv", name: "Swedish"),
        Language(code: "th", name: "Thai"),
        Language(code: "tr", name: "Turkish"),
        Language(code: "uk", name: "Ukrainian"),
        Language(code: "vi", name: "Vietnamese"),
    ]

    /// The "Type in" choice that types what you said in the language you said it.
    static let sameLanguage = "same"
    /// The "I speak" choice that lets Whisper work out the language.
    static let autoDetect = "auto"

    static let defaultTarget = english.code

    static func language(code: String?) -> Language? {
        languages.first { $0.code == code }
    }

    /// Whether the speech model can hear what you speak. English models hear only English,
    /// so they work when "I speak" is English, but not with auto-detect.
    static func canHear(spoken: String, model: WhisperModel) -> Bool {
        model.multilingual || spoken == english.code
    }

    /// Whether this "Type in" choice needs a translation model at all.
    static func translates(target: String) -> Bool {
        target != sameLanguage
    }

    /// Whether text Whisper heard in `heard` still has to be translated into `target`.
    /// Speaking the target language needs no translation.
    static func needsTranslation(heard: String?, target: String) -> Bool {
        translates(target: target) && heard != target
    }

    /// The translation steps from `source` to `target`. Straight there when one side is
    /// English, otherwise through English: Slovene to Spanish is Slovene to English, then
    /// English to Spanish. TranslateGemma was trained mostly from and into English, and a
    /// small model reads a messy transcript (Whisper's "Želj" for "Žal") much better on its
    /// way into English than into another language. It costs one more short step.
    static func steps(from source: String, to target: String) -> [(from: String, to: String)] {
        guard source != target else { return [] }
        if source == english.code || target == english.code { return [(source, target)] }
        return [(source, english.code), (english.code, target)]
    }

    /// The instruction for the AI cleanup model, which translates through voice edit's
    /// prompt (it has a translation example).
    static func instruction(from source: String?, to target: String) -> String {
        let to = language(code: target)?.name ?? target
        if let from = language(code: source)?.name {
            return "translate from \(from) to \(to)"
        }
        return "translate to \(to)"
    }

    /// Turns the model's output into the text to paste, or nil if there is none.
    ///
    /// Lighter than `EditGuard`: a translation of "I'm sorry, I can't come" must stay, so
    /// there is no refusal check. Only the wrapping small models add is removed.
    static func accept(_ output: String, for original: String) -> String? {
        var text = output.trimmingCharacters(in: .whitespacesAndNewlines)

        // Echoed tags from voice edit's prompt.
        text = text.replacingOccurrences(of: #"<instruction>[\s\S]*?</instruction>"#, with: "",
                                         options: .regularExpression)
        for tag in ["<text>", "</text>"] {
            text = text.replacingOccurrences(of: tag, with: "")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // "Here is the translation:" or "Spanish translation:" on its own line.
        let lines = text.components(separatedBy: "\n")
        if lines.count > 1, let first = lines.first?.trimmingCharacters(in: .whitespaces).lowercased(),
           first.hasSuffix(":"), first.count < 80,
           first.contains("translat") || first.hasPrefix("here") {
            text = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Quotes around the whole answer, when what you said had none.
        let quotes: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("„", "“"), ("«", "»")]
        let originalStart = original.trimmingCharacters(in: .whitespaces).first
        for (open, close) in quotes where text.count >= 2 && text.first == open && text.last == close
            && originalStart != open {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }

        return text.isEmpty ? nil : text
    }
}
