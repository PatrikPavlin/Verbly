import Foundation

/// Spoken commands, turned into formatting or an action after Whisper.
///
/// | Say                                                   | You get                          |
/// |-------------------------------------------------------|----------------------------------|
/// | "new line", "new paragraph"                           | a line break, a blank line       |
/// | "period" / "full stop", "comma", "question mark"      | `.` `,` `?`                      |
/// | "exclamation mark" / "exclamation point"              | `!`                              |
/// | "colon", "semicolon", "dash", "dot dot dot"/"ellipsis" | `:` `;` ` — ` `...`             |
/// | "open quote" … "close quote" (or "end quote", "unquote") | `"…"`                         |
/// | "open paren" … "close paren" (or "parenthesis")       | `(…)`                            |
/// | "scratch that"                                        | deletes the sentence before it   |
/// | "press enter" / "press return", at the very end       | pastes, then presses Return      |
///
/// Whisper writes the commands as words, often with its own punctuation around them:
/// "Dear John, new line. Thanks comma. See you." Whisper's guess next to a punctuation
/// command is dropped (the spoken one wins), and the next word gets the right case:
/// "Dear John,\nThanks, see you."
///
/// Words that are usually meant literally stay words: "a period of time", "the comma",
/// "a dash of salt" ("a", "the" and "of" give them away).
///
/// Runs after `Cleaner.basic`, which would otherwise squash the line breaks into spaces.
enum VoiceCommands {
    struct Result: Equatable {
        var text: String
        /// "press enter" was said at the end: press Return after pasting `text`.
        var pressEnter = false
    }

    static func apply(_ input: String) -> Result {
        var (text, pressEnter) = removingPressEnter(input)
        text = applyingInlineCommands(text)
        text = applyingScratchThat(text)
        text = tidySpacing(text)
        return Result(text: text, pressEnter: pressEnter)
    }

    // MARK: "press enter"

    private static let pressEnterRegex = try? NSRegularExpression(
        pattern: #"[\s,;:]*\b(?:press|hit)[\s-]+(?:the[\s-]+)?(?:enter|return)(?:[\s-]+key)?\b[\s,.;:!?]*$"#,
        options: [.caseInsensitive]
    )

    /// Only at the very end, so "press enter to continue" in the middle of a sentence is typed.
    private static func removingPressEnter(_ text: String) -> (String, Bool) {
        guard let regex = pressEnterRegex,
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text)
        else { return (text, false) }
        // The sentence's own end stays: "Sounds good. Press enter." pastes "Sounds good."
        return (String(text[..<range.lowerBound]), true)
    }

    // MARK: Punctuation and line breaks

    private enum Kind {
        /// "new line": keeps the punctuation before it, capitalizes the next word.
        case lineBreak(String)
        /// "period": ends a sentence, capitalizes the next word.
        case sentenceEnd(String)
        /// "comma": the next word stays in the middle of the sentence.
        case pause(String)
        /// "open quote": attaches to the next word.
        case open(String)
        /// "close quote": attaches to the word before.
        case close(String)

        /// Commands that are also ordinary words, so they are checked for "a", "the" and "of".
        var isAlsoAWord: Bool {
            switch self {
            case .sentenceEnd, .pause: return true
            case .lineBreak, .open, .close: return false
            }
        }
    }

    /// The spoken forms. Longer ones first, so "semicolon" is not read as "colon".
    private static let spokenCommands = [
        #"new[\s-]*paragraph"#, #"new[\s-]*line"#,
        #"full[\s-]*stop"#, "period", #"question[\s-]*mark"#, #"exclamation[\s-]*(?:mark|point)"#,
        #"semi[\s-]*colon"#, "colon", "comma", "karma", "dash", "ellipsis", #"dot[\s-]+dot[\s-]+dot"#,
        #"open[\s-]*quotes?"#, #"(?:close|end)[\s-]*quotes?"#, "unquote",
        #"open[\s-]*(?:paren|parenthesis|bracket)"#, #"close[\s-]*(?:paren|parenthesis|bracket)"#,
    ]

    /// Group 1: Whisper's punctuation before the command. Group 2: the command.
    /// Group 3: Whisper's punctuation after it. The spaces around it are part of the match.
    private static let inlineRegex = try? NSRegularExpression(
        pattern: #"\s*([,.;:!?]*)\s*\b("# + spokenCommands.joined(separator: "|") + #")\b([,.;:!?]*)\s*"#,
        options: [.caseInsensitive]
    )

    private static func kind(of spoken: String) -> Kind? {
        let key = spoken.lowercased().filter(\.isLetter)
        switch key {
        case "newparagraph": return .lineBreak("\n\n")
        case "newline": return .lineBreak("\n")
        case "period", "fullstop": return .sentenceEnd(".")
        case "questionmark": return .sentenceEnd("?")
        case "exclamationmark", "exclamationpoint": return .sentenceEnd("!")
        case "comma", "karma": return .pause(",")
        case "colon": return .pause(":")
        case "semicolon": return .pause(";")
        case "dash": return .pause("—")
        case "ellipsis", "dotdotdot": return .pause("...")
        case "openquote", "openquotes": return .open("\"")
        case "closequote", "closequotes", "endquote", "endquotes", "unquote": return .close("\"")
        case "openparen", "openparenthesis", "openbracket": return .open("(")
        case "closeparen", "closeparenthesis", "closebracket": return .close(")")
        default: return nil
        }
    }

    /// Words before a command word that mean it was said as a word: "a period", "the comma".
    private static let wordMarkers: Set<String> = [
        "a", "an", "the", "this", "that", "these", "those", "each", "every", "per", "one",
        "my", "your", "his", "her", "its", "our", "their", "no", "any", "some", "another",
    ]

    private enum NextCase { case upper, lower }

    /// Words given to Whisper as a hint while voice commands are on. Without it, a "comma"
    /// said on its own is often heard as "Karma."
    static let whisperHints = ["comma"]

    /// Whisper's "Karma." for a spoken "comma": on its own, with Whisper's punctuation after
    /// it, and capitalized or after punctuation, as Whisper writes a word it heard alone.
    /// "Good karma." and "karma is real" stay.
    private static func isMisheardComma(_ spoken: String, before: String, after: String) -> Bool {
        guard !after.isEmpty else { return false }
        return !before.isEmpty || spoken.first?.isUppercase == true
    }

    private static func applyingInlineCommands(_ text: String) -> String {
        guard let regex = inlineRegex else { return text }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard !matches.isEmpty else { return text }

        var out = ""
        var pending: NextCase?
        var cursor = text.startIndex

        func appendText(_ chunk: Substring) {
            guard !chunk.isEmpty else { return }
            if let mode = pending {
                let (changed, done) = changingCase(of: chunk, to: mode)
                out += changed
                if done { pending = nil }
            } else {
                out += chunk
            }
        }

        for match in matches {
            guard let whole = Range(match.range, in: text),
                  let commandRange = Range(match.range(at: 2), in: text),
                  let kind = kind(of: String(text[commandRange]))
            else { continue }
            let spoken = String(text[commandRange])
            let before = Range(match.range(at: 1), in: text).map { String(text[$0]) } ?? ""
            let after = Range(match.range(at: 3), in: text).map { String(text[$0]) } ?? ""
            let next = text[whole.upperBound...]

            if spoken.lowercased() == "karma", !isMisheardComma(spoken, before: before, after: after) {
                continue // real karma
            }
            if kind.isAlsoAWord, before.isEmpty,
               wordMarkers.contains(lastWord(of: text[..<whole.lowerBound])) || firstWord(of: next) == "of" {
                continue // a word, not a command: it stays in the text as it is
            }

            appendText(text[cursor..<whole.lowerBound])
            cursor = whole.upperBound

            switch kind {
            case .lineBreak(let breaks):
                out += before + breaks
                pending = .upper
            case .sentenceEnd(let mark):
                out += mark + " "
                pending = .upper
            case .pause(let mark):
                out += mark == "—" ? " — " : mark + " "
                // Whisper heard a sentence end after the command ("Hello comma. How are you")
                // and capitalized the next word; it continues the sentence instead.
                pending = after.contains(where: { ".!?".contains($0) }) ? .lower : nil
            case .open(let mark):
                out += before + " " + mark
            case .close(let mark):
                // Punctuation before a closing quote goes inside it: hello." Not for ")".
                out += (mark == "\"" ? before : "") + mark + " "
            }
        }
        appendText(text[cursor...])
        return out
    }

    /// Changes the first word of `chunk`. Returns whether the change is done, or still
    /// waits for a later chunk because this one has no word yet (only spaces).
    private static func changingCase(of chunk: Substring, to mode: NextCase) -> (String, Bool) {
        guard let index = chunk.firstIndex(where: { !$0.isWhitespace && !"\"(".contains($0) }) else {
            return (String(chunk), false)
        }
        let first = chunk[index]
        guard first.isLetter else { return (String(chunk), true) } // a number or symbol: leave it

        let word = chunk[index...].prefix(while: { $0.isLetter || $0 == "'" || $0 == "’" })
        let replacement: String
        switch mode {
        case .upper:
            replacement = first.uppercased()
        case .lower:
            // Keep "I", "I'm" and acronyms like "NASA" or "OK".
            let isPronounI = word == "I" || word.hasPrefix("I'") || word.hasPrefix("I’")
            let isAcronym = word.count > 1 && word.allSatisfy { !$0.isLetter || $0.isUppercase }
            replacement = isPronounI || isAcronym ? String(first) : first.lowercased()
        }
        var result = String(chunk[..<index]) + replacement
        result += chunk[chunk.index(after: index)...]
        return (result, true)
    }

    private static func lastWord(of text: Substring) -> String {
        let trimmed = text.reversed().drop(while: { $0.isWhitespace })
        return String(trimmed.prefix(while: { $0.isLetter }).reversed()).lowercased()
    }

    private static func firstWord(of text: Substring) -> String {
        String(text.drop(while: { $0.isWhitespace }).prefix(while: { $0.isLetter })).lowercased()
    }

    // MARK: "scratch that"

    private static let scratchRegex = try? NSRegularExpression(
        pattern: #"[,;:—-]?\s*\bscratch[\s-]+that\b[,.;:!?]*\s*"#,
        options: [.caseInsensitive]
    )

    /// "I'll be there at 5. Scratch that. I'll be there at 6." -> "I'll be there at 6."
    /// Deletes back to the previous sentence end or line break, within this dictation.
    private static func applyingScratchThat(_ input: String) -> String {
        guard let regex = scratchRegex else { return input }
        var text = input
        while let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) {
            let kept = droppingLastSentence(text[..<range.lowerBound])
            var rest = String(text[range.upperBound...])
            let startsSentence = kept.isEmpty || kept.last.map { ".!?\n".contains($0) } == true
            if startsSentence { rest = changingCase(of: Substring(rest), to: .upper).0 }
            let separator = kept.isEmpty || kept.hasSuffix("\n") || rest.isEmpty ? "" : " "
            text = kept + separator + rest
        }
        return text
    }

    private static func droppingLastSentence(_ text: Substring) -> String {
        var chars = Array(text)
        // The sentence being scratched may end in its own punctuation: "at 5." or "at 5,".
        while let last = chars.last, last == " " || last == "\t" || ",.;:!?—-".contains(last) {
            chars.removeLast()
        }
        var i = chars.count - 1
        while i >= 0 {
            let c = chars[i]
            if c == "\n" { break }
            // A sentence end is followed by a space; "5.5" is not one.
            if ".!?".contains(c), i + 1 < chars.count, chars[i + 1].isWhitespace { break }
            i -= 1
        }
        return i >= 0 ? String(chars[...i]) : ""
    }

    // MARK: Spacing

    private static func tidySpacing(_ input: String) -> String {
        var text = input
        let rules: [(String, String)] = [
            (#"[ \t]+\n"#, "\n"),                 // no spaces at line ends
            (#"\n[ \t]+"#, "\n"),                 // or line starts
            (#"[ \t]{2,}"#, " "),
            (#"[ \t]+([,.;:!?)])"#, "$1"),        // "hello )" -> "hello)"
            (#"\([ \t]+"#, "("),
            (#"([,;:])(?:[ \t]*[,;:])+"#, "$1"),  // "Hello,, there" when Whisper doubled a comma
        ]
        for (pattern, template) in rules {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
    }
}
