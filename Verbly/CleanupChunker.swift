import Foundation

/// Cuts a long dictation into short pieces for AI cleanup, and puts the cleaned pieces back
/// together.
///
/// Small models clean one or two sentences well, but on a long text they get lazy: they hand
/// back the text almost unchanged, keep "you know" and "12, no wait, 1", or quietly drop a
/// sentence. They are also slow on long texts, which ran into the time limit, and then
/// nothing was cleaned at all. Short pieces fix all three: each piece is cleaned (and checked
/// by `CleanupGuard`) on its own, so one bad piece no longer throws away the whole cleanup.
///
/// Rules:
/// - Line breaks are kept exactly and never sit inside a piece, so a greeting line
///   ("Hi Marko,") or a list item is its own piece.
/// - Sentences are grouped into pieces of about `target` words. A sentence longer than that
///   stays whole.
/// - A sentence that corrects the one before it ("No, wait, on Friday.") or is very short
///   stays with the sentence before it, so the model sees what it corrects.
enum CleanupChunker {
    struct Piece: Equatable {
        /// The text the model cleans.
        var text: String
        /// What came after it in the dictation: " ", "\n", "\n\n" or "" for the last piece.
        var separator: String
    }

    /// Texts up to this many words are cleaned in one go, as before.
    static let singleLimit = 45
    /// About how many words go in one piece of a longer text.
    static let target = 30

    static func split(_ text: String, target: Int = Self.target, singleLimit: Int = Self.singleLimit) -> [Piece] {
        guard wordCount(text) > singleLimit else { return [Piece(text: text, separator: "")] }

        var pieces: [Piece] = []
        for (line, lineBreak) in lines(of: text) {
            var current = ""
            var currentWords = 0
            for sentence in sentences(of: line) {
                let words = wordCount(sentence)
                let joinsPrevious = startsWithCorrection(sentence) || words < 4
                if !current.isEmpty, currentWords + words > target, !joinsPrevious {
                    pieces.append(Piece(text: current, separator: " "))
                    current = ""
                    currentWords = 0
                }
                current += current.isEmpty ? sentence : " " + sentence
                currentWords += words
            }
            pieces.append(Piece(text: current, separator: lineBreak))
        }
        // An empty line between two paragraphs: its break goes on the piece before it.
        var merged: [Piece] = []
        for piece in pieces {
            if piece.text.isEmpty, !merged.isEmpty {
                merged[merged.count - 1].separator += piece.separator
            } else {
                merged.append(piece)
            }
        }
        return merged
    }

    /// The pieces back as one text, with their line breaks and spaces.
    static func join(_ pieces: [Piece]) -> String {
        pieces.map { $0.text + $0.separator }.joined()
    }

    /// The line breaks at the end of `text` ("...the list\n" from a spoken "new line"), which
    /// the model drops and the cleaned text gets back.
    static func trailingLineBreaks(of text: String) -> String {
        String(text.reversed().prefix { $0 == "\n" })
    }

    // MARK: Helpers

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    /// Each line with the line break after it ("" after the last line).
    private static func lines(of text: String) -> [(String, String)] {
        let parts = text.components(separatedBy: "\n")
        return parts.enumerated().map { index, line in
            (line.trimmingCharacters(in: .whitespaces), index < parts.count - 1 ? "\n" : "")
        }
    }

    /// Splits a line after ".", "!" or "?" when a space and a capital letter or digit follow.
    /// "Dr. Smith" or "3.5" stay together; a stray split now and then is harmless.
    private static func sentences(of line: String) -> [String] {
        guard !line.isEmpty else { return [] }
        var result: [String] = []
        var current = ""
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            current.append(chars[i])
            if ".!?".contains(chars[i]), i + 2 < chars.count, chars[i + 1] == " ",
               chars[i + 2].isUppercase || chars[i + 2].isNumber {
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
                i += 1 // skip the space
            }
            i += 1
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    /// Openers of a sentence that corrects the one before it. Not "I mean": that more often
    /// starts a new thought ("I mean, it's not a big deal"), and glued long pieces together.
    private static let correctionOpeners = [
        "no", "nope", "wait", "sorry", "actually", "or rather", "rather",
        "correction", "scratch that", "make that", "not", "oops",
    ]

    private static func startsWithCorrection(_ sentence: String) -> Bool {
        let lower = sentence.lowercased()
        return correctionOpeners.contains { opener in
            guard lower.hasPrefix(opener) else { return false }
            guard let after = lower.dropFirst(opener.count).first else { return true }
            return !after.isLetter
        }
    }
}
