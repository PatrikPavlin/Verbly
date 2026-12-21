import Foundation

/// A downloaded model that Verbly no longer uses, with what it takes up on disk.
struct StoredModel: Identifiable, Equatable, Sendable {
    enum Kind: Sendable { case speech, cleanup }

    /// The first folder's path, which is unique.
    var id: String { folders.first?.path ?? title }
    let title: String
    let kind: Kind
    /// Everything that belongs to the model. Deleting all of them removes it completely.
    let folders: [URL]
    let bytes: Int64

    var size: String { ModelStorage.format(bytes) }
}

/// Finds and deletes downloaded models that are not selected in Settings.
///
/// Verbly only ever looks in its own places and only at models it downloads itself:
/// - Speech (Whisper): ~/Library/Application Support/Verbly/Models (and .../Murmur/Models,
///   in case the rename could not move it). Every Whisper model there that is not the one
///   picked in Settings is unused, including ones from older versions of the app.
/// - AI cleanup (MLX): the Hugging Face cache (~/.cache/huggingface/hub), which other apps
///   can share, so only the repos of the AI models Verbly offers (cleanup and translation) are ever
///   touched there.
///
/// The models picked in Settings are always kept, even while AI cleanup is turned off.
/// Pure Foundation, so it can be tested without WhisperKit or MLX.
enum ModelStorage {
    /// The folder where WhisperKit puts its models, under each of Verbly's model folders.
    static let whisperRepoPath = "models/argmaxinc/whisperkit-coreml"

    /// What to keep and where to look. `scan` only reads; `delete` removes.
    struct Layout: Sendable {
        /// Verbly's model folders (…/Application Support/Verbly/Models and the old Murmur one).
        var speechBases: [URL]
        /// The picked Whisper model's WhisperKit name, for example "base.en".
        var keepSpeechID: String
        /// Where the picked Whisper model was saved after it loaded, if it ever did.
        var keepSpeechFolder: URL?
        /// The Hugging Face hub cache.
        var hubCache: URL
        /// Every cleanup model Verbly offers: title and Hugging Face repo ID.
        var cleanupModels: [(title: String, repo: String)]
        /// The picked cleanup model's repo ID.
        var keepCleanupRepo: String
    }

    /// The models that can be deleted, speech models first, largest first.
    static func unusedModels(in layout: Layout, titleForSpeechFolder: (String) -> String) -> [StoredModel] {
        unusedSpeechModels(in: layout, titleFor: titleForSpeechFolder) + unusedCleanupModels(in: layout)
    }

    // MARK: Speech models

    private static func unusedSpeechModels(in layout: Layout, titleFor: (String) -> String) -> [StoredModel] {
        let files = FileManager.default
        let keep = layout.keepSpeechFolder?.standardizedFileURL.path
        var found: [StoredModel] = []

        for base in layout.speechBases {
            let repo = base.appendingPathComponent(whisperRepoPath, isDirectory: true)
            guard let names = try? files.contentsOfDirectory(atPath: repo.path) else { continue }
            for name in names where !name.hasPrefix(".") {
                let folder = repo.appendingPathComponent(name, isDirectory: true)
                guard isDirectory(folder) else { continue }
                if folder.standardizedFileURL.path == keep { continue }
                // Not loaded yet in this version, so no saved folder: go by the name,
                // for example "openai_whisper-base.en" for "base.en".
                if keep == nil, isFolder(name, for: layout.keepSpeechID) { continue }

                // The download notes for this model live in the repo's .cache folder.
                let notes = repo.appendingPathComponent(".cache/huggingface/download/\(name)", isDirectory: true)
                let folders = [folder] + (files.fileExists(atPath: notes.path) ? [notes] : [])
                found.append(StoredModel(title: titleFor(name), kind: .speech,
                                         folders: folders, bytes: size(of: folders)))
            }
        }
        return found.sorted { $0.bytes > $1.bytes }
    }

    /// True if a WhisperKit model folder name belongs to the model with this name.
    /// "openai_whisper-large-v3-v20240930_626MB" belongs to "large-v3-v20240930_626MB".
    static func isFolder(_ folderName: String, for modelID: String) -> Bool {
        folderName == modelID || folderName.hasSuffix("whisper-" + modelID)
    }

    // MARK: AI cleanup models

    private static func unusedCleanupModels(in layout: Layout) -> [StoredModel] {
        let files = FileManager.default
        var found: [StoredModel] = []
        for model in layout.cleanupModels where model.repo != layout.keepCleanupRepo {
            let name = "models--" + model.repo.replacingOccurrences(of: "/", with: "--")
            let folders = [
                layout.hubCache.appendingPathComponent(name, isDirectory: true),
                layout.hubCache.appendingPathComponent(".metadata/\(name)", isDirectory: true),
                layout.hubCache.appendingPathComponent(".locks/\(name)", isDirectory: true),
            ].filter { files.fileExists(atPath: $0.path) }
            // Only the model itself counts; notes and locks alone are not a download.
            guard let first = folders.first, first.lastPathComponent == name else { continue }
            found.append(StoredModel(title: model.title, kind: .cleanup,
                                     folders: folders, bytes: size(of: folders)))
        }
        return found.sorted { $0.bytes > $1.bytes }
    }

    // MARK: Deleting

    /// Deletes the models' folders. Returns the bytes freed and the models that could not
    /// be deleted (fully or partly), with the reason.
    static func delete(_ models: [StoredModel]) -> (freed: Int64, failures: [String]) {
        var freed: Int64 = 0
        var failures: [String] = []
        for model in models {
            var failed = false
            for folder in model.folders where FileManager.default.fileExists(atPath: folder.path) {
                do {
                    try FileManager.default.removeItem(at: folder)
                } catch {
                    failed = true
                    failures.append("\(model.title): \(error.localizedDescription)")
                }
            }
            if !failed { freed += model.bytes }
        }
        return (freed, failures)
    }

    // MARK: Sizes

    /// Space taken on disk. Symbolic links (the Hugging Face cache's snapshots point at its
    /// blobs) are not followed, so nothing is counted twice.
    static func size(of folders: [URL]) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        var total: Int64 = 0
        for folder in folders {
            guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { continue }
            for case let file as URL in walker {
                guard let values = try? file.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true else { continue }
                total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    // MARK: Where things are on this Mac

    /// ~/Library/Application Support/Verbly/Models, and the Murmur one if it is still there.
    static var defaultSpeechBases: [URL] {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return [] }
        return ["Verbly", "Murmur"].map {
            support.appendingPathComponent("\($0)/Models", isDirectory: true)
        }
    }

    /// The Hugging Face hub cache, found the same way swift-huggingface finds it:
    /// HF_HUB_CACHE, then HF_HOME/hub, then ~/.cache/huggingface/hub.
    static var defaultHubCache: URL {
        let env = ProcessInfo.processInfo.environment
        if let path = env["HF_HUB_CACHE"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        if let path = env["HF_HOME"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
                .appendingPathComponent("hub", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".cache/huggingface/hub", isDirectory: true)
    }
}
