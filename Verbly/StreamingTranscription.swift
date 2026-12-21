import Foundation

/// The words heard so far in a streaming dictation, for the pill. A separate object, so
/// live updates redraw only the pill and not the menu bar menu.
@MainActor
final class LiveText: ObservableObject {
    @Published fileprivate(set) var text = ""

    func reset() { text = "" }
}

/// Streaming transcription (Settings > Speech model, off by default): transcribes while
/// you are still talking, so the words show up in the pill and the text pastes almost
/// right away when you let go.
///
/// The recording is cut into pieces at pauses (see `StreamingChunker`). A finished piece
/// is transcribed once and kept. Between pieces, the words of the piece you are speaking
/// now are guessed again and again, only for the pill. When you let go, only the audio
/// after the last kept piece is left to transcribe, which is a few seconds at most.
/// Cleanup, voice commands, AI cleanup and the dictionary then run on the whole text,
/// exactly as without streaming.
@MainActor
final class StreamingSession {
    private let transcriber: Transcriber
    private let hints: [String]
    private let live: LiveText
    /// Copies the recording from a sample index on, while it is still recording.
    private let samplesFrom: (Int) -> [Float]

    /// The kept pieces' text, in order.
    private var pieces: [String] = []
    /// Where the audio that is not kept yet starts, in samples since the recording began.
    private var keptEnd: Int
    /// The latest guess for the audio after `keptEnd`, and where that audio ended.
    private var guess: (end: Int, text: String)?
    private var loop: Task<Void, Never>?
    /// True while a finished piece is being transcribed. That pass is worth waiting for.
    private var keepingPiece = false
    private var stopping = false

    /// How often to look at the recording.
    private static let interval: Duration = .milliseconds(300)
    /// Guess only once there is this much new audio (0.4 s): fewer passes, same feel.
    private static let minNewAudio = 6_400

    /// - Parameter skip: samples to leave out at the start (the start sound).
    init(transcriber: Transcriber, hints: [String], live: LiveText, skip: Int,
         samplesFrom: @escaping (Int) -> [Float]) {
        self.transcriber = transcriber
        self.hints = hints
        self.live = live
        self.samplesFrom = samplesFrom
        keptEnd = skip
        live.reset()
    }

    func start() {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: StreamingSession.interval)
                guard let self, !Task.isCancelled, !self.stopping else { return }
                do {
                    try await self.step()
                } catch {
                    // A failed pass is not a failed dictation: finish() transcribes
                    // everything that is not kept yet.
                    return
                }
            }
        }
    }

    /// One look at the recording: keep a finished piece, or guess the current one.
    private func step() async throws {
        let pending = samplesFrom(keptEnd)

        if let cut = StreamingChunker.cut(in: pending) {
            let piece = Array(pending[..<cut])
            keepingPiece = true
            defer { keepingPiece = false }
            let text = StreamingChunker.isQuiet(piece) ? "" : try await transcriber.transcribe(piece, hints: hints)
            guard !Task.isCancelled else { return }
            pieces.append(text)
            keptEnd += cut
            guess = nil
            show()
            return
        }

        let end = keptEnd + pending.count
        let newAudio = end - (guess?.end ?? keptEnd)
        guard newAudio >= Self.minNewAudio else { return }
        let text = try await transcriber.transcribe(pending, hints: hints)
        guard !Task.isCancelled else { return }
        guess = (end, text)
        show()
    }

    private func show() {
        live.text = StreamingChunker.join(pieces + [guess?.text ?? ""])
    }

    /// The whole recording's text. `samples` is everything recorded, from `AudioRecorder.stop()`.
    /// Lets a piece that is being kept finish (a guess is stopped instead), then
    /// transcribes only what is left.
    func finish(_ samples: [Float]) async throws -> String {
        stopping = true
        if !keepingPiece { loop?.cancel() }
        await loop?.value
        loop = nil

        let start = min(keptEnd, samples.count)
        let rest = Array(samples[start...])
        let restText: String
        if let guess, guess.end <= samples.count, guess.end >= start,
           StreamingChunker.isQuiet(Array(samples[guess.end...])) {
            // Nothing was said after the last guess (you stopped talking, then let go),
            // so the guess is the final text for that part. Nothing left to transcribe.
            restText = guess.text
        } else {
            restText = try await transcriber.transcribe(rest, hints: hints)
        }
        return StreamingChunker.join(pieces + [restText])
    }

    /// The recording was cancelled or discarded.
    func cancel() {
        stopping = true
        loop?.cancel()
        loop = nil
        live.reset()
    }
}
