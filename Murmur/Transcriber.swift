import Foundation
import WhisperKit

/// A Whisper model the user can pick in Settings. `id` is the WhisperKit model name.
/// Murmur is English only: the language is forced to English, so the multilingual
/// large models work too (there is no English-only large model).
struct WhisperModel: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String

    static let base = WhisperModel(id: "base.en", title: "Base (English)",
                                   detail: "Small download and fast, but makes more mistakes.")
    static let small = WhisperModel(id: "small.en", title: "Small (English)",
                                    detail: "Good balance of speed and accuracy.")
    static let large = WhisperModel(id: "large-v3-v20240930_626MB", title: "Large v3 (626 MB)",
                                    detail: "Most accurate for its size. Recommended.")
    static let largeTurbo = WhisperModel(id: "large-v3-v20240930_turbo", title: "Large v3 Turbo",
                                         detail: "Fastest large model, for Macs with 16 GB of memory or more.")

    static let all: [WhisperModel] = [.base, .small, .large, .largeTurbo]
    static let `default` = WhisperModel.base

    static func with(id: String?) -> WhisperModel? {
        all.first { $0.id == id }
    }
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
    /// the Neural Engine. This can take minutes once, then it is fast.
    /// Does nothing if that model is already loaded. If loading fails, the model that was
    /// loaded before stays in use.
    func load(model: String) async throws {
        if pipe != nil, loadedModel == model { return }

        // WhisperKit's default model folder is ~/Documents/huggingface, which makes macOS
        // ask for Documents access. Keep models in Application Support instead.
        let folder = try Self.modelsFolder()
        let kit = try await WhisperKit(WhisperKitConfig(model: model, downloadBase: folder))

        // Warm-up: the first real transcription is slow without this.
        _ = try? await kit.transcribe(audioArray: [Float](repeating: 0, count: 16_000),
                                      decodeOptions: decodeOptions)

        // Swap only now, so dictation keeps working with the old model until the new one is ready.
        pipe = kit
        loadedModel = model
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        guard let pipe else { throw TranscriberError.notLoaded }

        // 1. Skip near-silence. Whisper hallucinates ("Thank you.") on silence.
        let rms = sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1)))
        guard rms > 0.003 else { return "" }

        // 2. Transcribe.
        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: decodeOptions)
        let text = results.map(\.text).joined(separator: " ")

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// English only: no language detection, which is faster and avoids short clips being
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

    /// ~/Library/Application Support/Murmur/Models
    private static func modelsFolder() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                  in: .userDomainMask,
                                                  appropriateFor: nil,
                                                  create: true)
        let folder = support.appendingPathComponent("Murmur/Models", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
