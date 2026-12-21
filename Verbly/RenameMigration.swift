import Foundation

/// Verbly was called Murmur before (bundle ID `com.patrikpavlin.murmur`). On the first launch
/// as Verbly this brings the old settings and the downloaded speech models over, so the
/// dictionary, the hotkey and the chosen models stay and nothing is downloaded again.
///
/// macOS permissions cannot be brought over: they belong to the bundle ID, so the user
/// allows the microphone, Accessibility and Input Monitoring once more.
enum RenameMigration {
    private static let oldBundleID = "com.patrikpavlin.murmur"
    private static let oldFolderName = "Murmur"
    private static let newFolderName = "Verbly"
    private static let doneKey = "migratedFromMurmur"

    /// Call before anything reads the settings. Does nothing after the first run.
    static func runOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        copySettings(into: defaults)
        moveModels(defaults: defaults)
        defaults.set(true, forKey: doneKey)
    }

    /// Copies every setting Murmur saved, unless Verbly already has its own value for it.
    private static func copySettings(into defaults: UserDefaults) {
        guard let old = defaults.persistentDomain(forName: oldBundleID), !old.isEmpty else { return }
        for (key, value) in old where defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
        NSLog("Verbly: copied \(old.count) settings from Murmur")
    }

    /// Moves ~/Library/Application Support/Murmur (the Whisper models) to .../Verbly and
    /// points the saved model folders at the new place. The AI cleanup models live in
    /// ~/.cache/huggingface, which both names share, so they need nothing.
    private static func moveModels(defaults: UserDefaults) {
        let files = FileManager.default
        guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let oldFolder = support.appendingPathComponent(oldFolderName, isDirectory: true)
        let newFolder = support.appendingPathComponent(newFolderName, isDirectory: true)
        guard files.fileExists(atPath: oldFolder.path), !files.fileExists(atPath: newFolder.path) else { return }

        do {
            try files.moveItem(at: oldFolder, to: newFolder)
        } catch {
            // The old paths are still saved and still valid, so the models load from there.
            NSLog("Verbly: could not move the Murmur models folder: \(error.localizedDescription)")
            return
        }

        let key = Transcriber.savedFoldersKey
        guard var folders = defaults.dictionary(forKey: key) as? [String: String] else { return }
        let oldPrefix = oldFolder.path + "/"
        let newPrefix = newFolder.path + "/"
        for (model, path) in folders where path.hasPrefix(oldPrefix) {
            folders[model] = newPrefix + path.dropFirst(oldPrefix.count)
        }
        defaults.set(folders, forKey: key)
    }
}
