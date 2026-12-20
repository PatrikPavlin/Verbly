import Foundation

/// Spoken formatting commands: "new line" and "new paragraph".
///
/// Whisper writes them as words, often with its own punctuation around them:
/// "Dear John, new line. Thanks for the update." Punctuation before the command is kept
/// (it belongs to what came before), punctuation right after it is dropped, and the next
/// word gets a capital letter: "Dear John,\nThanks for the update."
///
/// Runs after `Cleaner.basic`, which would otherwise squash the line breaks into spaces.
enum VoiceCommands {
    private static let regex = try? NSRegularExpression(
        pattern: #"\s*\b(new[\s-]*paragraph|new[\s-]*line)\b[,.;:!?]*\s*"#,
        options: [.caseInsensitive]
    )

    static func apply(_ text: String) -> String {
        guard let regex else { return text }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard !matches.isEmpty else { return text }

        let source = text as NSString
        let result = NSMutableString(string: text)
        // Back to front, so earlier ranges stay valid while later text changes length.
        for match in matches.reversed() {
            let command = source.substring(with: match.range(at: 1)).lowercased()
            result.replaceCharacters(in: match.range, with: command.hasSuffix("paragraph") ? "\n\n" : "\n")
        }
        return capitalizingLineStarts(result as String)
    }

    /// "Hello\nthanks" -> "Hello\nThanks"
    private static func capitalizingLineStarts(_ text: String) -> String {
        var out = ""
        var atLineStart = false
        for character in text {
            if character == "\n" {
                atLineStart = true
                out.append(character)
            } else if atLineStart, character.isLetter {
                out += character.uppercased()
                atLineStart = false
            } else {
                if atLineStart, !character.isWhitespace { atLineStart = false }
                out.append(character)
            }
        }
        return out
    }
}
