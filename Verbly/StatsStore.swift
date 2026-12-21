import AppKit

/// Keeps the dictation stats in ~/Library/Application Support/Verbly/stats.json.
/// The file holds numbers and app names only. Nothing in it is ever sent anywhere.
@MainActor
final class StatsStore: ObservableObject {
    @Published private(set) var stats = DictationStats()
    /// Why the stats could not be saved, for Settings > Stats.
    @Published private(set) var saveError: String?

    private let file: URL

    nonisolated static let defaultFile = URL.applicationSupportDirectory
        .appending(path: "Verbly", directoryHint: .isDirectory)
        .appending(path: "stats.json")

    init(file: URL = StatsStore.defaultFile) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return } // no stats yet
        do {
            stats = try JSONDecoder().decode(DictationStats.self, from: data)
        } catch {
            // Damaged: set it aside instead of writing over it with the next dictation.
            let aside = file.deletingPathExtension().appendingPathExtension("damaged.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: file, to: aside)
        }
    }

    /// Counts a dictation that was just typed.
    func record(_ text: String, speaking: TimeInterval, waiting: TimeInterval, appID: String, appName: String?) {
        let words = DictationStats.wordCount(text)
        guard words > 0 else { return }
        stats.add(words: words, speaking: speaking, waiting: waiting, appID: appID, appName: appName)
        save()
    }

    func reset() {
        stats = DictationStats()
        save()
    }

    private func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(stats).write(to: file, options: .atomic)
            saveError = nil
        } catch {
            saveError = "Could not save the stats: \(error.localizedDescription)"
        }
    }
}
