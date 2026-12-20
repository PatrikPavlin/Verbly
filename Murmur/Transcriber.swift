import Foundation
import WhisperKit

/// Turns 16 kHz mono samples into text with WhisperKit (Whisper on Core ML, fully on-device).
actor Transcriber {
    enum TranscriberError: LocalizedError {
        case notLoaded
        var errorDescription: String? { "The speech model is not loaded yet." }
    }

    /// "base" while developing (small, quick download).
    /// Switch to "large-v3-v20240930_626MB" for release (best accuracy for the size).
    let modelName: String

    /// nil = detect the language of every dictation automatically.
    /// Set a code such as "en", "sl" or "es" to force one language (faster and more accurate).
    let language: String?

    private var pipe: WhisperKit?

    init(modelName: String = "base", language: String? = nil) {
        self.modelName = modelName
        self.language = language
    }

    /// First launch downloads the model from Hugging Face and compiles it for the
    /// Neural Engine. This can take minutes once, then it is fast.
    func load() async throws {
        guard pipe == nil else { return } // already loaded: "Try again" must not reload it

        // WhisperKit's default model folder is ~/Documents/huggingface, which makes macOS
        // ask for Documents access. Keep models in Application Support instead.
        let folder = try Self.modelsFolder()
        let kit = try await WhisperKit(WhisperKitConfig(model: modelName, downloadBase: folder))

        // Warm-up: the first real transcription is slow without this.
        _ = try? await kit.transcribe(audioArray: [Float](repeating: 0, count: 16_000),
                                      decodeOptions: decodeOptions)
        pipe = kit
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

    /// Without `detectLanguage: true` WhisperKit always assumes English.
    /// `skipSpecialTokens` keeps tokens like <|en|> and <|0.00|> out of the text.
    private var decodeOptions: DecodingOptions {
        DecodingOptions(
            language: language,
            detectLanguage: language == nil,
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
