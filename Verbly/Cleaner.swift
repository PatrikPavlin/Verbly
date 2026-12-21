import Foundation

/// Fast rule-based tidy-up of Whisper output, before the optional AI cleanup (LLMCleaner).
enum Cleaner {
    static func basic(_ raw: String) -> String {
        var t = raw

        // Remove Whisper special tokens like <|en|> if any slipped through
        t = t.replacingOccurrences(of: #"<\|[^|]*\|>"#, with: "", options: .regularExpression)

        // Remove tags like [BLANK_AUDIO] or (music)
        t = t.replacingOccurrences(of: #"[\[\(][^\]\)]*[\]\)]"#, with: "", options: .regularExpression)

        // Remove filler words, together with the comma before them:
        // "I, uh, think" -> "I think", "Um, so" -> "so"
        t = t.replacingOccurrences(of: #"(,\s*)?\b(um+|uh+|erm|hmm+)\b[,.]?"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])

        // "you know" between commas is always a filler, and the small AI model often keeps it:
        // "next week, you know, because" -> "next week, because", "the end, you know." -> "the end."
        // "Do you know, John?" and "if you know the way" have no comma before it, so they stay.
        t = t.replacingOccurrences(of: #",\s*you know\s*(,|(?=[.!?]))"#, with: "$1",
                                   options: [.regularExpression, .caseInsensitive])
        // The same at the very start: "So, I was thinking" / "You know, it works" -> "I was thinking".
        t = t.replacingOccurrences(of: #"^\s*(so|you know),\s+"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])

        // Collapse spaces and remove spaces before punctuation
        t = t.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+([,.!?;:])"#, with: "$1", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)

        // Drop punctuation left dangling at the start (", so" -> "so")
        while let first = t.first, ",.;:".contains(first) {
            t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        // Capitalize the first letter
        guard let first = t.first else { return "" }
        return first.uppercased() + t.dropFirst()
    }
}
