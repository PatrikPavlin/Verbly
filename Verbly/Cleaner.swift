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

        // Fillers between commas, which the small AI model often keeps: "you know" always,
        // "like" only between two commas ("I like it", "looks like a cover" stay). Which comma
        // stays depends on what is around it:
        // "them and, you know, most of it"  -> "them and most of it"   (after and/but/or/so)
        // "too tight, like, we would need"  -> "too tight, we would need" (a new clause follows)
        // "it's been, like, really cold"    -> "it's been really cold"
        // "the end, you know."              -> "the end."
        // "Do you know, John?" and "if you know the way" have no comma before it, so they stay.
        let filler = #"(?:you know|like)"#
        t = t.replacingOccurrences(of: #"\b(and|but|or|so|because),\s*"# + filler + #"\s*,\s*"#, with: "$1 ",
                                   options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #",\s*"# + filler + #"\s*,\s*(?=(?:i|we|you|he|she|they|it|there|this|that|because|but|so|and)\b)"#,
                                   with: ", ", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #",\s*"# + filler + #"\s*,\s*"#, with: " ",
                                   options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #",\s*you know\s*(?=[.!?])"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])
        // The same at the very start: "So, I was thinking" / "You know, it works" -> "I was thinking".
        t = t.replacingOccurrences(of: #"^\s*(so|you know),\s+"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])

        // A small word said twice, often around a removed filler: "the, uh, the train" ->
        // "the train", "I, I think" -> "I think". Only words that are never right twice
        // ("that that" and "had had" can be).
        t = t.replacingOccurrences(of: #"\b(the|an|to|of|in|on|at|for|with|and|but|i|we|my|our|your)(?:,?\s+\1)+\b"#,
                                   with: "$1", options: [.regularExpression, .caseInsensitive])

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
