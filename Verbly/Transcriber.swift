import Foundation
import WhisperKit

/// A Whisper model the user can pick in Settings. `id` is the WhisperKit model name.
/// Dictation is English only: the language is forced to English, so the multilingual
/// large models work too (there is no English-only large model). Only translate mode
/// uses other languages, and only with a `multilingual` model.
struct WhisperModel: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    /// Knows about 100 languages. The ".en" models know English only.
    let multilingual: Bool

    static let base = WhisperModel(id: "base.en", title: "Base (English)",
                                   detail: "Small download and fast, but makes more mistakes.",
                                   multilingual: false)
    static let small = WhisperModel(id: "small.en", title: "Small (English)",
                                    detail: "Good balance of speed and accuracy.",
                                    multilingual: false)
    // Both large models are Large v3 Turbo (OpenAI's 2024-09-30 release), in two builds.
    static let large = WhisperModel(id: "large-v3-v20240930_626MB", title: "Large v3 (626 MB)",
                                    detail: "Most accurate for its size. Recommended.",
                                    multilingual: true)
    static let largeTurbo = WhisperModel(id: "large-v3-v20240930_turbo", title: "Large v3 Turbo",
                                         detail: "Fastest large model, for Macs with 16 GB of memory or more.",
                                         multilingual: true)

    static let all: [WhisperModel] = [.base, .small, .large, .largeTurbo]
    static let `default` = WhisperModel.base

    static func with(id: String?) -> WhisperModel? {
        all.first { $0.id == id }
    }
}

/// What `Transcriber.load` is doing, for the progress shown in the menu and in Settings.
enum ModelLoadPhase: Equatable, Sendable {
    /// Downloading from Hugging Face, 0...1. Counted in files, not bytes, so it can
    /// stay on one number for a while during the big weights file.
    case downloading(Double)
    /// Loading the model and compiling it for the Neural Engine. WhisperKit reports no progress for this.
    case preparing
}

/// Turns 16 kHz mono samples into text with WhisperKit (Whisper on Core ML, fully on-device).
actor Transcriber {
    enum TranscriberError: LocalizedError {
        case notLoaded
        var errorDescription: String? { "The speech model is not loaded yet." }
    }

    private var pipe: WhisperKit?
    private var loadedModel: String?

    /// Loads a model by its WhisperKit name, for example "base.en".
    ///
    /// The first time a model is used it is downloaded from Hugging Face and compiled for
    /// the Neural Engine. This can take minutes once, then it is fast and works offline.
    /// Does nothing if that model is already loaded. If loading fails, the model that was
    /// loaded before stays in use.
    ///
    /// `onPhase` reports progress. It is called from a background thread.
    func load(model: String,
              onPhase: @escaping @Sendable (ModelLoadPhase) -> Void = { _ in }) async throws {
        if pipe != nil, loadedModel == model { return }

        // WhisperKit's default model folder is ~/Documents/huggingface, which makes macOS
        // ask for Documents access. Keep models in Application Support instead.
        let base = try Self.modelsFolder()

        let kit: WhisperKit
        if let saved = await loadSaved(model: model, base: base, onPhase: onPhase) {
            kit = saved
        } else {
            // First use of this model, or the copy on disk is missing or broken.
            onPhase(.downloading(0))
            let folder = try await WhisperKit.download(
                variant: model,
                downloadBase: base,
                progressCallback: { progress in onPhase(.downloading(progress.fractionCompleted)) }
            )
            onPhase(.preparing)
            kit = try await WhisperKit(Self.config(model: model, base: base, folder: folder))
            Self.saveFolder(folder, for: model)
        }

        // Warm-up: the first real transcription is slow without this.
        _ = try? await kit.transcribe(audioArray: [Float](repeating: 0, count: 16_000),
                                      decodeOptions: decodeOptions)

        // Swap only now, so dictation keeps working with the old model until the new one is ready.
        pipe = kit
        loadedModel = model
    }

    /// - Parameter hints: words to spell right (names, brands, code terms), from the custom
    ///   dictionary. They are given to Whisper as a prompt, which nudges it toward those
    ///   spellings. Empty = no prompt.
    func transcribe(_ samples: [Float], hints: [String] = []) async throws -> String {
        guard let pipe else { throw TranscriberError.notLoaded }

        // 1. Skip near-silence. Whisper hallucinates ("Thank you.") on silence.
        guard !Self.isSilent(samples) else { return "" }

        // 2. Transcribe, with the dictionary words as a prompt.
        let prompt = prompt(for: hints, tokenizer: pipe.tokenizer)
        var options = decodeOptions
        options.promptTokens = prompt?.tokens
        var text = try await run(pipe, samples, options)

        // 3. A prompt can make Whisper copy the word list or return nothing on a short clip.
        //    Then transcribe again without it: plain Whisper beats a broken result.
        if let prompt, prompt.isEcho(of: text) {
            text = try await run(pipe, samples, decodeOptions)
        }
        return text
    }

    /// True for near-silence, which is not transcribed.
    static func isSilent(_ samples: [Float]) -> Bool {
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
        return rms <= 0.003
    }

    /// What Whisper heard in translate mode: the text in the language it was spoken, and
    /// that language's code ("sl"). WhisperKit falls back to "en" if it cannot tell.
    struct Heard: Sendable {
        let text: String
        let language: String?
    }

    /// Translate mode: writes down what was said in the language it was said in.
    /// `language` nil = Whisper detects it (one short extra step).
    ///
    /// Dictation never comes here; it uses `transcribe(_:hints:)`, which forces English.
    /// There is no dictionary prompt: it is English text and could pull Whisper toward
    /// English. The dictionary is still applied to the result.
    func transcribe(anyLanguage samples: [Float], language: String?) async throws -> Heard {
        guard let pipe else { throw TranscriberError.notLoaded }
        guard !Self.isSilent(samples) else { return Heard(text: "", language: language) }

        let options = DecodingOptions(
            task: .transcribe,
            language: language,
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: true
        )
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        let text = results.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Heard(text: text, language: language ?? results.first?.language)
    }

    /// The last prompt, so the words are not tokenized again on every dictation.
    private var cachedPrompt: (hints: [String], model: String?, prompt: Prompt?)?

    private func prompt(for hints: [String], tokenizer: (any WhisperTokenizer)?) -> Prompt? {
        if let cachedPrompt, cachedPrompt.hints == hints, cachedPrompt.model == loadedModel {
            return cachedPrompt.prompt
        }
        let prompt = Prompt(hints: hints, tokenizer: tokenizer)
        cachedPrompt = (hints, loadedModel, prompt)
        return prompt
    }

    private func run(_ pipe: WhisperKit, _ samples: [Float], _ options: DecodingOptions) async throws -> String {
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        return results.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The dictionary words as Whisper prompt tokens: " Glossary: Kubernetes, SwiftUI, Verbly."
    /// Whisper reads the prompt as text that came before this clip, so it prefers
    /// those spellings. It is a nudge, not a rule; the dictionary still fixes the rest.
    struct Prompt {
        let words: [String]
        let tokens: [Int]

        /// Whisper keeps at most 223 prompt tokens. Verbly stays well under that: a long
        /// prompt makes Whisper slower and more likely to copy it into the text.
        static let maxTokens = 120

        init?(hints: [String], tokenizer: (any WhisperTokenizer)?) {
            guard let tokenizer else { return nil }
            let limit = tokenizer.specialTokens.specialTokenBegin
            let encode = { (text: String) in tokenizer.encode(text: text).filter { $0 < limit } }

            // Add words until the token budget is used up. The first words win.
            var kept: [String] = []
            var tokens: [Int] = []
            for word in hints {
                let candidate = kept + [word]
                let encoded = encode(" Glossary: " + candidate.joined(separator: ", ") + ".")
                guard encoded.count <= Self.maxTokens else { break }
                kept = candidate
                tokens = encoded
            }
            guard !kept.isEmpty else { return nil }
            words = kept
            self.tokens = tokens
        }

        /// True if `text` looks like Whisper copied the prompt instead of hearing speech.
        func isEcho(of text: String) -> Bool {
            if text.isEmpty { return true } // the clip was loud enough to hold speech
            if text.range(of: "glossary:", options: .caseInsensitive) != nil { return true }
            // Three or more dictionary words in a row, in prompt order.
            guard words.count >= 3 else { return false }
            let run = words.prefix(3).joined(separator: ", ")
            return text.range(of: run, options: .caseInsensitive) != nil
        }
    }

    /// Dictation is English only: no language detection, which is faster and avoids short clips being
    /// mistaken for another language. `skipSpecialTokens` keeps tokens like <|en|> and
    /// <|0.00|> out of the text.
    private var decodeOptions: DecodingOptions {
        DecodingOptions(
            language: "en",
            detectLanguage: false,
            skipSpecialTokens: true,
            withoutTimestamps: true
        )
    }

    // MARK: Model files on disk

    /// Loads a model that was downloaded before straight from disk, with no network.
    /// (Given only a model name, WhisperKit asks Hugging Face for the file list on every
    /// launch, so Verbly would not start without internet.)
    /// Returns nil if this model was never downloaded or its files are missing or broken.
    private func loadSaved(model: String, base: URL,
                           onPhase: @Sendable (ModelLoadPhase) -> Void) async -> WhisperKit? {
        guard let folder = Self.savedFolder(for: model) else { return nil }
        onPhase(.preparing)
        return try? await WhisperKit(Self.config(model: model, base: base, folder: folder))
    }

    /// Load the model from `folder` and never download. The tokenizer is cached under `base`.
    private static func config(model: String, base: URL, folder: URL) -> WhisperKitConfig {
        WhisperKitConfig(model: model, downloadBase: base, modelFolder: folder.path,
                         load: true, download: false)
    }

    /// Where each model was downloaded to, by model name. Saved after the model loaded once.
    static let savedFoldersKey = "modelFolders"   // also used by RenameMigration

    static func savedFolder(for model: String) -> URL? {
        let folders = UserDefaults.standard.dictionary(forKey: savedFoldersKey) as? [String: String]
        guard let path = folders?[model], FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Forgets saved folders that are gone, for example after Settings deleted unused models.
    static func forgetMissingFolders() {
        guard let folders = UserDefaults.standard.dictionary(forKey: savedFoldersKey) as? [String: String] else { return }
        let existing = folders.filter { FileManager.default.fileExists(atPath: $0.value) }
        if existing.count != folders.count {
            UserDefaults.standard.set(existing, forKey: savedFoldersKey)
        }
    }

    private static func saveFolder(_ folder: URL, for model: String) {
        var folders = UserDefaults.standard.dictionary(forKey: savedFoldersKey) as? [String: String] ?? [:]
        folders[model] = folder.path
        UserDefaults.standard.set(folders, forKey: savedFoldersKey)
    }

    /// ~/Library/Application Support/Verbly/Models (ModelStorage looks there too)
    private static func modelsFolder() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask,
                                                  appropriateFor: nil,
                                                  create: true)
        let folder = support.appendingPathComponent("Verbly/Models", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
