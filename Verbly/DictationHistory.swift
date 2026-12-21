import Foundation

/// One finished dictation, shown in the menu under Recent Dictations.
struct Dictation: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let date: Date

    /// "14:05  Hello, this is a test of…" on one line, for the menu.
    var menuTitle: String {
        "\(timeText)  \(preview)"
    }

    /// "14:05"
    var timeText: String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// The text on one line, cut after 50 characters.
    var preview: String {
        let oneLine = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if oneLine.isEmpty {
            return "(line break)"
        } else if oneLine.count > 50 {
            return String(oneLine.prefix(50)).trimmingCharacters(in: .whitespaces) + "…"
        }
        return oneLine
    }
}

/// The last 20 dictations, newest first, so text is never lost when a paste goes to the
/// wrong place. Kept in memory only: it is gone when Verbly quits.
struct DictationHistory {
    static let limit = 20

    private(set) var items: [Dictation] = []

    mutating func add(_ text: String, at date: Date = Date()) {
        items.insert(Dictation(text: text, date: date), at: 0)
        if items.count > Self.limit {
            items.removeLast(items.count - Self.limit)
        }
    }

    mutating func clear() {
        items.removeAll()
    }
}
