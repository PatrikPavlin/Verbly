import Foundation

/// Decides where to cut a growing recording into pieces, for streaming transcription.
///
/// Whisper is most accurate on whole phrases, so a piece ends in a pause in your speech,
/// never in the middle of a word. A piece that is done is transcribed once and kept, so
/// when you let go of the key only the last few seconds still need transcribing.
/// 16 kHz mono samples, like everything Verbly records. Foundation only, so it is tested.
enum StreamingChunker {
    static let sampleRate = 16_000

    /// Loudness is measured in steps of 0.1 s.
    static let window = 1_600
    /// A piece is at least 4 s long. Short pieces give Whisper too little context and
    /// make more cuts mid-sentence.
    static let minPiece = 4 * sampleRate
    /// A piece is at most 24 s long: Whisper hears 30 s at a time. If you talk that long
    /// without a pause, the piece ends at the quietest moment instead.
    static let maxPiece = 24 * sampleRate
    /// A pause is 0.6 s of quiet. Shorter gaps happen between words in one sentence.
    static let pauseLength = 6 * window

    /// Quieter than this is never speech (the Transcriber skips clips below 0.003).
    static let silenceFloor: Float = 0.004

    /// Where to end the next piece of `samples`, the audio that is not transcribed yet,
    /// as a count of samples from its start. nil = keep listening.
    ///
    /// The cut is in the middle of the last pause that starts at least `minPiece` in, so
    /// a little quiet stays on both sides of it.
    static func cut(in samples: [Float]) -> Int? {
        let levels = windowLevels(samples)
        let minWindows = minPiece / window
        guard levels.count > minWindows else { return nil }

        let threshold = quietThreshold(for: levels)
        let pauseWindows = pauseLength / window

        // The last run of quiet windows that is long enough and whose middle is past minPiece.
        var best: Int?
        var runStart: Int?
        for (i, level) in levels.enumerated() {
            if level < threshold {
                if runStart == nil { runStart = i }
            } else {
                runStart = nil
            }
            guard let start = runStart, i - start + 1 >= pauseWindows else { continue }
            let middle = (start + i + 1) / 2
            if middle >= minWindows { best = middle }
        }
        if let best { return best * window }

        // No pause: cut a long piece at its quietest moment, so it fits Whisper's 30 s.
        guard samples.count >= maxPiece else { return nil }
        let searchEnd = min(levels.count, maxPiece / window)
        guard searchEnd > minWindows else { return nil }
        var quietest = minWindows
        for i in minWindows..<searchEnd where levels[i] < levels[quietest] {
            quietest = i
        }
        return quietest * window + window / 2
    }

    /// True if `samples` hold no speech: every 0.1 s step is near-silent. Used when you let
    /// go of the key: if nothing was said since the last live result, that result is final.
    static func isQuiet(_ samples: [Float]) -> Bool {
        windowLevels(samples).allSatisfy { $0 < silenceFloor * 2 }
    }

    /// Loudness (RMS) of each full 0.1 s step.
    static func windowLevels(_ samples: [Float]) -> [Float] {
        let count = samples.count / window
        guard count > 0 else { return [] }
        return (0..<count).map { w in
            var sum: Float = 0
            for s in samples[(w * window)..<((w + 1) * window)] { sum += s * s }
            return (sum / Float(window)).squareRoot()
        }
    }

    /// What counts as a pause depends on the mic and the room, so it is measured against
    /// your speech: an eighth of a typical loud step (the 80th percentile), never below the floor.
    static func quietThreshold(for levels: [Float]) -> Float {
        guard !levels.isEmpty else { return silenceFloor }
        let sorted = levels.sorted()
        let loud = sorted[min(sorted.count - 1, sorted.count * 8 / 10)]
        return max(silenceFloor, loud / 8)
    }

    /// Joins transcribed pieces into one text, skipping empty ones.
    static func join(_ pieces: [String]) -> String {
        pieces.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
