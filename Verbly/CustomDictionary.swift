import Foundation

/// One custom dictionary entry: when Whisper writes `heard`, Verbly types `replacement`.
struct DictionaryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var heard: String
    var replacement: String
}

extension DictionaryEntry {
    /// Replaces every entry's `heard` text with its `replacement`.
    ///
    /// - Whole words only, so "ai" does not change "said".
    /// - Any letter case, and any spacing between the words of a phrase.
    /// - One pass over the text, so one replacement is never replaced again by another entry.
    /// - Longer phrases win, so "git hub actions" beats "git hub".
    static func apply(_ entries: [DictionaryEntry], to text: String) -> String {
        let usable = entries
            .map { (heard: $0.heard.trimmingCharacters(in: .whitespacesAndNewlines),
                    replacement: $0.replacement.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.heard.isEmpty }
            .sorted { $0.heard.count > $1.heard.count }
        guard !usable.isEmpty, !text.isEmpty else { return text }

        // One capture group per entry: (?<!\w)(?:(swift\s+ui)|(git\s+hub))(?!\w)
        let groups = usable.map { entry -> String in
            let words = entry.heard
                .split(whereSeparator: \.isWhitespace)
                .map { NSRegularExpression.escapedPattern(for: String($0)) }
            return "(" + words.joined(separator: #"\s+"#) + ")"
        }
        let pattern = #"(?<!\w)(?:"# + groups.joined(separator: "|") + #")(?!\w)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }

        let result = NSMutableString(string: text)
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        // Back to front, so earlier ranges stay valid while later text changes length.
        for match in matches.reversed() {
            guard let index = (0..<usable.count).first(where: { match.range(at: $0 + 1).location != NSNotFound })
            else { continue }
            result.replaceCharacters(in: match.range, with: usable[index].replacement)
        }

        var out = result as String
        if usable.contains(where: { $0.replacement.isEmpty }) {
            // An empty replacement deletes the word: tidy the space it leaves behind.
            out = out.replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression)
            out = out.replacingOccurrences(of: #" +([,.!?;:])"#, with: "$1", options: .regularExpression)
            out = out.replacingOccurrences(of: #"[,;:]+([,.!?;:])"#, with: "$1", options: .regularExpression) // "works,." -> "works."
            out = out.trimmingCharacters(in: .whitespaces)
        }
        return out
    }
}

extension DictionaryEntry {
    static func hintWords(from entries: [DictionaryEntry]) -> [String] {
        var seen = Set<String>()
        return entries
            .map { $0.replacement.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
}

/// Words Whisper keeps getting wrong (names, brands, code terms) and what to type instead,
/// for example "swift ui" → "SwiftUI". Edited in Settings > Dictionary, saved in UserDefaults.
@MainActor
final class CustomDictionary: ObservableObject {
    @Published var entries: [DictionaryEntry] {
        didSet { save() }
    }

    private static let defaultsKey = "customDictionary"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode([DictionaryEntry].self, from: data) {
            entries = saved
        } else {
            entries = []
        }
    }

    func apply(to text: String) -> String {
        DictionaryEntry.apply(entries, to: text)
    }

    /// The spellings to teach Whisper: every "Verbly types" word, each once, in list order.
    /// An entry with only the right side filled in is a hint and nothing else.
    var hintWords: [String] {
        DictionaryEntry.hintWords(from: entries)
    }

    func addEntry() {
        entries.append(DictionaryEntry(heard: "", replacement: ""))
    }

    func removeEntry(_ id: DictionaryEntry.ID) {
        entries.removeAll { $0.id == id }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
