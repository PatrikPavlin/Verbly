import AppKit
import SwiftUI

/// UserDefaults keys for the saved settings. Settings reads some of them with @AppStorage.
enum SettingsKey {
    static let pushToTalkKey = "pushToTalkKey"
    static let model = "model"
    static let playSounds = "playSounds"       // on by default
    static let startSound = "startSound"       // StartSound id; missing = Soft
    static let stopSound = "stopSound"         // StopSound id; missing = Pop
    static let voiceCommands = "voiceCommands" // on by default
    static let aiCleanup = "aiCleanup"         // on by default
    static let cleanupModel = "cleanupModel"
    static let appStyles = "appStyles"         // on by default
    static let handsFree = "handsFree"         // on by default
    static let microphone = "microphone"       // Core Audio UID; missing = macOS default input
    static let dictionaryHints = "dictionaryHints" // on by default
    static let voiceEdit = "voiceEdit"         // on by default
    static let voiceEditKey = "voiceEditKey"   // PushToTalkKey id; missing = Right Command
    static let streaming = "streamingTranscription" // off by default
    static let translate = "translate"         // off by default
    static let translateKey = "translateKey"   // PushToTalkKey id; missing = Right Control
    static let translateTarget = "translateTarget" // language code or "same"; missing = English
    static let translateSpoken = "translateSpoken" // language code or "auto"; missing = auto
    static let translator = "translator"       // Translator id; missing = TranslateGemma
    static let countStats = "countStats"       // on by default
    static let typingSpeed = "typingSpeed"     // words a minute; missing = DictationStats.defaultTypingSpeed
}

/// The state machine that wires everything together:
///
///     loadingModel → idle ⇄ recording → transcribing → idle
///                      └── needsPermissions / error
///
/// The same states serve voice edit (`isEditing`): the recording is an instruction, and
/// "transcribing" also covers the AI rewrite of the selected text. Translate mode
/// (`isTranslating`) works the same way, with the translation as the AI step.
///
/// The AI cleanup model loads on the side and never blocks dictation: until it is
/// ready (or if it fails), the rule-based cleaner alone is used.
@MainActor
final class DictationController: ObservableObject {
    static let shared = DictationController()

    enum State: Equatable {
        case needsPermissions, loadingModel, idle, recording, transcribing
        case error(String)
    }

    @Published private(set) var state: State = .loadingModel
    /// A problem with one dictation (mic or transcription). Shown in the menu; the app stays usable.
    @Published private(set) var lastError: String?

    /// The push-to-talk key, chosen in Settings. Right Option by default.
    @Published private(set) var pushToTalkKey: PushToTalkKey
    /// The Whisper model, chosen in Settings. Base (English) by default.
    @Published private(set) var model: WhisperModel
    /// What the model load is doing while `state == .loadingModel` (download % or preparing).
    @Published private(set) var loadPhase: ModelLoadPhase = .preparing

    /// While transcribing: false = Whisper is running, true = the AI cleanup is running.
    @Published private(set) var isPolishing = false
    /// How the current recording is controlled, for the pill (a lock in hands-free mode).
    @Published private(set) var recordingMode: RecordingMode = .holding

    /// Voice edit on or off, and its key, chosen in Settings. On, with Right Command, by default.
    @Published private(set) var voiceEditEnabled: Bool
    @Published private(set) var voiceEditKey: PushToTalkKey
    /// True while recording or carrying out a voice edit instead of a dictation.
    @Published private(set) var isEditing = false
    /// Translate mode on or off, its key, and what you speak and want typed. Off by default.
    @Published private(set) var translateEnabled: Bool
    @Published private(set) var translateKey: PushToTalkKey
    /// A language code, or `Translation.sameLanguage`.
    @Published private(set) var translateTarget: String
    /// A language code, or `Translation.autoDetect`.
    @Published private(set) var translateSpoken: String
    @Published private(set) var translator: Translator
    /// TranslateGemma, when it is the translator. The cleanup model's is `cleanupStatus`.
    @Published private(set) var translatorStatus: CleanupStatus = .off
    /// True while recording or carrying out a translation instead of a dictation.
    @Published private(set) var isTranslating = false
    /// A short message in the pill ("Select some text first"), gone after a moment.
    @Published private(set) var pillNotice: String?

    /// The AI cleanup model, chosen in Settings, and where it is.
    @Published private(set) var cleanupModel: CleanupModel
    @Published private(set) var cleanupStatus: CleanupStatus = .off

    /// The mic chosen in Settings, by its Core Audio UID. nil = the macOS default input.
    @Published private(set) var microphoneUID: String?
    /// The Mac's microphones, kept current as devices come and go. For the Settings picker.
    let microphones = Microphones()

    /// Words Whisper gets wrong and what to type instead. Edited in Settings > Dictionary.
    let dictionary = CustomDictionary()
    /// The last 20 dictations, for Recent Dictations in the menu. Memory only.
    @Published private(set) var history = DictationHistory()

    /// Words, time and apps per day, for Settings > Stats. Numbers only, saved on this Mac.
    let stats = StatsStore()

    /// Live mic loudness for the waveform. A separate object, so 20 level updates per
    /// second redraw only the pill and not the whole menu bar menu.
    let levels = AudioLevels()
    /// The words heard so far while streaming transcription is on, for the pill.
    let liveText = LiveText()

    private let hotkey = HotkeyMonitor()
    private let recorder = AudioRecorder()
    private let transcriber = Transcriber()
    private let cleaner = LLMCleaner()
    /// TranslateGemma, loaded only while translate mode uses it.
    private let translationModel = LLMCleaner()
    private var translatorLoad: Task<Void, Never>?
    /// On Macs with little memory TranslateGemma is "parked": out of memory while you do
    /// not translate, loaded again when you press the translate key (see `parksTranslator`).
    private(set) var translatorParked = false
    private var translatorParkTimer: Task<Void, Never>?
    /// Loads a parked TranslateGemma while you speak. The translation waits for it.
    private var translatorWake: Task<Void, Never>?

    /// With 8 GB, Whisper Large, the cleanup model and TranslateGemma (about 2.5 GB in
    /// memory) together made the Mac swap and lag. There, TranslateGemma leaves memory
    /// 2 minutes after the last translation, and loads again (from disk, a few seconds)
    /// while you speak the next one. With 16 GB or more it stays loaded.
    static let parksTranslator = ProcessInfo.processInfo.physicalMemory < 12 * 1024 * 1024 * 1024
    private static let translatorIdleTime: Duration = .seconds(120)
    /// Transcribes while you talk, when streaming is on. One per dictation.
    private var streaming: StreamingSession?
    private var cleanupLoad: Task<Void, Never>?
    /// The app you were in when you pressed the key, for its cleanup tone.
    private var targetBundleID = ""
    private var targetAppName: String?
    /// Ends a quick tap that was not followed by a second press (see `keyReleased`).
    private var pendingLockTimer: Task<Void, Never>?
    private let pill = PillWindow()
    private let settingsWindow = SettingsWindow()
    private var recordingStart = Date()
    /// Whether this recording began with a start sound, whose first 0.15 s are then dropped.
    private var playedStartSound = false
    private var isStarting = false
    /// Changes with every recording, so late results from an older one are ignored.
    private var recordingID = UUID()
    /// Reads the selected text for a voice edit, started when the edit key is pressed.
    private var selectionTask: Task<String?, Never>?
    private var noticeTimer: Task<Void, Never>?

    /// The start sound is short (every choice is 0.15 s at most), but the mic can pick it up
    /// from the speakers. Its 0.15 s (16 kHz) are dropped from the recording, or a near-silent
    /// press could make Whisper invent text ("Thank you.") instead of being skipped as silence.
    private static let startSoundSamples = 2_400

    /// How long after a quick tap a second press turns on hands-free mode.
    private static let doubleTapWindow: Duration = .milliseconds(350)

    enum RecordingMode {
        /// Push-to-talk: recording while the key is held.
        case holding
        /// The key was tapped quickly; recording continues briefly in case a second tap follows.
        case pendingLock
        /// Hands-free: recording until the key is pressed again (or Esc).
        case locked
    }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            SettingsKey.playSounds: true,
            SettingsKey.voiceCommands: true,
            SettingsKey.aiCleanup: true,
            SettingsKey.appStyles: true,
            SettingsKey.handsFree: true,
            SettingsKey.dictionaryHints: true,
            SettingsKey.voiceEdit: true,
            SettingsKey.countStats: true,
        ])
        let dictationKey = PushToTalkKey.with(id: defaults.string(forKey: SettingsKey.pushToTalkKey)) ?? .rightOption
        pushToTalkKey = dictationKey
        voiceEditEnabled = defaults.bool(forKey: SettingsKey.voiceEdit)
        let editKey = PushToTalkKey.editKey(savedID: defaults.string(forKey: SettingsKey.voiceEditKey),
                                            dictationKey: dictationKey)
        voiceEditKey = editKey
        translateEnabled = defaults.bool(forKey: SettingsKey.translate) // missing = off
        translateKey = PushToTalkKey.translateKey(savedID: defaults.string(forKey: SettingsKey.translateKey),
                                                  taken: [dictationKey, editKey])
        translateTarget = defaults.string(forKey: SettingsKey.translateTarget) ?? Translation.defaultTarget
        translateSpoken = defaults.string(forKey: SettingsKey.translateSpoken) ?? Translation.autoDetect
        translator = Translator.with(id: defaults.string(forKey: SettingsKey.translator)) ?? .default
        model = WhisperModel.with(id: defaults.string(forKey: SettingsKey.model)) ?? .default
        cleanupModel = CleanupModel.with(id: defaults.string(forKey: SettingsKey.cleanupModel)) ?? .default
        microphoneUID = defaults.string(forKey: SettingsKey.microphone)
        recorder.microphoneUID = microphoneUID
    }

    var aiCleanupEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.aiCleanup) }
    /// AI cleanup and voice edit share one model, loaded while either is on (and for
    /// translate mode when it translates with that model).
    var wantsAIModel: Bool {
        aiCleanupEnabled || voiceEditEnabled || (translatesWith == .cleanupModel)
    }
    /// TranslateGemma is loaded only while translate mode translates with it.
    private var wantsTranslatorModel: Bool { translatesWith == .translateGemma }
    /// The model translate mode needs right now, or nil when it needs none (off, or
    /// "Type in" is "Same language").
    var translatesWith: Translator? {
        guard translateEnabled, Translation.translates(target: translateTarget) else { return nil }
        return translator
    }
    /// Where the model that translates is.
    var activeTranslatorStatus: CleanupStatus {
        translator == .translateGemma ? translatorStatus : cleanupStatus
    }
    private var appStylesEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.appStyles) }
    private var handsFreeEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.handsFree) }

    private var playsSounds: Bool { UserDefaults.standard.bool(forKey: SettingsKey.playSounds) }
    private var startSound: StartSound {
        StartSound.with(id: UserDefaults.standard.string(forKey: SettingsKey.startSound)) ?? .default
    }
    private var stopSound: StopSound {
        StopSound.with(id: UserDefaults.standard.string(forKey: SettingsKey.stopSound)) ?? .default
    }
    private var voiceCommandsEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.voiceCommands) }
    private var dictionaryHintsEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.dictionaryHints) }
    /// Off by default: a missing key reads as false.
    private var streamingEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.streaming) }

    /// Words Whisper should spell right in a dictation: the dictionary words, plus
    /// "comma" so Whisper does not hear it as "Karma."
    private var dictationHints: [String] {
        (dictionaryHintsEnabled ? dictionary.hintWords : [])
            + (voiceCommandsEnabled ? VoiceCommands.whisperHints : [])
    }

    var menuIcon: String {
        switch state {
        case .recording:                return "waveform.circle.fill"
        case .transcribing:             return "ellipsis.circle"
        case .needsPermissions, .error: return "exclamationmark.triangle"
        default:                        return "waveform"
        }
    }

    // MARK: Startup

    /// Asks for permissions, loads the model and starts listening for the hotkey.
    /// Safe to call again ("Try again" in the menu).
    func start() {
        guard !isStarting else { return }
        isStarting = true

        Task { [self] in // the controller lives for the whole app
            defer { isStarting = false }
            hotkey.stop()
            lastError = nil

            let mic = await Permissions.requestMic()
            if !Permissions.accessibility { Permissions.requestAccessibility() }
            if !Permissions.inputMonitoring { Permissions.requestInputMonitoring() }

            guard mic, Permissions.accessibility, Permissions.inputMonitoring else {
                state = .needsPermissions
                return
            }

            state = .loadingModel
            do {
                try await loadModel(model) // does nothing if it is already loaded
            } catch {
                state = .error("Model failed to load: \(error.localizedDescription)")
                return
            }

            hotkey.key = pushToTalkKey
            hotkey.editKey = voiceEditEnabled ? voiceEditKey : nil
            hotkey.translateKey = translateEnabled ? translateKey : nil
            hotkey.onPress    = { [weak self] role in self?.keyPressed(role) }
            hotkey.onRelease  = { [weak self] _ in self?.keyReleased() }
            hotkey.onCancel   = { [weak self] in self?.cancelRecording(quietly: false) }
            hotkey.onOtherKey = { [weak self] in self?.cancelRecording(quietly: true) }

            // If this fails right after granting Input Monitoring, quit and reopen the app once.
            guard hotkey.start() else {
                state = .needsPermissions
                return
            }

            state = .idle
            // Only the first time: "Try again" must not start a second download.
            if wantsAIModel, cleanupLoad == nil { loadCleanupModel() }
            if wantsTranslatorModel, translatorLoad == nil { loadTranslatorModel() }
        }
    }

    // MARK: Settings

    func openSettings() {
        settingsWindow.show(controller: self)
    }

    private var keys: HotkeyAssignment {
        HotkeyAssignment(dictate: pushToTalkKey, edit: voiceEditKey, translate: translateKey)
    }

    /// The actions that are turned on. Dictation always is.
    private var activeRoles: Set<HotkeyRole> {
        var roles: Set<HotkeyRole> = [.dictate]
        if voiceEditEnabled { roles.insert(.edit) }
        if translateEnabled { roles.insert(.translate) }
        return roles
    }

    func key(for role: HotkeyRole) -> PushToTalkKey {
        keys[role]
    }

    /// The other action that uses `key`, or nil if `role` can have it.
    func action(using key: PushToTalkKey, besides role: HotkeyRole) -> HotkeyRole? {
        keys.action(using: key, besides: role, active: activeRoles)
    }

    /// Takes effect right away: the next key press uses the new key.
    /// Does nothing if another action uses the key; Settings greys those out.
    func setKey(_ key: PushToTalkKey, for role: HotkeyRole) {
        let old = keys
        guard state != .recording, let new = old.picking(key, for: role, active: activeRoles) else { return }
        for changed in HotkeyRole.allCases where new[changed] != old[changed] {
            store(new[changed], for: changed)
        }
    }

    private func store(_ key: PushToTalkKey, for role: HotkeyRole) {
        switch role {
        case .dictate:
            pushToTalkKey = key
            hotkey.key = key
            UserDefaults.standard.set(key.id, forKey: SettingsKey.pushToTalkKey)
        case .edit:
            voiceEditKey = key
            hotkey.editKey = voiceEditEnabled ? key : nil
            UserDefaults.standard.set(key.id, forKey: SettingsKey.voiceEditKey)
        case .translate:
            translateKey = key
            hotkey.translateKey = translateEnabled ? key : nil
            UserDefaults.standard.set(key.id, forKey: SettingsKey.translateKey)
        }
    }

    // MARK: Voice edit settings

    func setVoiceEdit(_ enabled: Bool) {
        guard enabled != voiceEditEnabled else { return }
        voiceEditEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: SettingsKey.voiceEdit)
        hotkey.editKey = enabled ? voiceEditKey : nil
        updateAIModel()
    }

    // MARK: Translate settings

    func setTranslate(_ enabled: Bool) {
        guard enabled != translateEnabled else { return }
        translateEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: SettingsKey.translate)
        hotkey.translateKey = enabled ? translateKey : nil
        updateTranslationModels()
    }

    func setTranslateTarget(_ code: String) {
        guard code != translateTarget else { return }
        translateTarget = code
        UserDefaults.standard.set(code, forKey: SettingsKey.translateTarget)
        updateTranslationModels()
    }

    func setTranslateSpoken(_ code: String) {
        guard code != translateSpoken else { return }
        translateSpoken = code
        UserDefaults.standard.set(code, forKey: SettingsKey.translateSpoken)
    }

    func setTranslator(_ newTranslator: Translator) {
        guard newTranslator != translator else { return }
        translator = newTranslator
        UserDefaults.standard.set(newTranslator.id, forKey: SettingsKey.translator)
        updateTranslationModels()
    }

    /// Loads what translate mode needs now and frees what nothing uses any more.
    private func updateTranslationModels() {
        updateAIModel()
        if wantsTranslatorModel {
            if translatorStatus == .off { loadTranslatorModel() }
        } else if translatorStatus != .off || translatorLoad != nil {
            translatorLoad?.cancel()
            translatorLoad = nil
            translatorParkTimer?.cancel()
            translatorParkTimer = nil
            translatorWake = nil
            translatorParked = false
            translatorStatus = .off
            Task { await translationModel.unload() }
        }
    }

    /// Low-memory Macs only: unload TranslateGemma once it has not been used for a while.
    private func scheduleTranslatorPark() {
        guard Self.parksTranslator else { return }
        translatorParkTimer?.cancel()
        translatorParkTimer = Task {
            try? await Task.sleep(for: Self.translatorIdleTime)
            guard !Task.isCancelled, translatorStatus == .ready, translatorWake == nil,
                  !(isTranslating && state != .idle) else { return }
            translatorParked = true
            await translationModel.unload()
        }
    }

    /// The translate key was pressed: load a parked TranslateGemma while you speak.
    private func wakeTranslator() {
        translatorParkTimer?.cancel()
        translatorParkTimer = nil
        guard translatorParked, translatorWake == nil else { return }
        translatorWake = Task {
            try? await translationModel.load(.translateGemma, onProgress: { _ in })
            translatorParked = false
            translatorWake = nil // the translation waiting on it keeps its own reference
            scheduleTranslatorPark() // in case the recording was cancelled
        }
    }

    /// Loads TranslateGemma in the background; the first time it downloads about 2.2 GB.
    func loadTranslatorModel() {
        translatorLoad?.cancel()
        translatorStatus = .loading
        translatorLoad = Task {
            do {
                try await translationModel.load(.translateGemma, onProgress: { status in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { self.showTranslatorProgress(status) }
                    }
                })
                guard !Task.isCancelled else { return }
                translatorStatus = .ready
                translatorParked = false
                scheduleTranslatorPark()
            } catch {
                guard !Task.isCancelled else { return }
                translatorStatus = .failed(error.localizedDescription)
            }
        }
    }

    private func showTranslatorProgress(_ status: CleanupStatus) {
        guard wantsTranslatorModel, translatorStatus != .ready else { return }
        if case .downloading(let old) = translatorStatus, case .downloading(let new) = status,
           Int(old * 100) == Int(new * 100) {
            return
        }
        if translatorStatus != status { translatorStatus = status }
    }

    /// Takes effect on the next recording. nil = follow the macOS default input.
    /// If the chosen mic is unplugged, Verbly records from the default input until it is back.
    func setMicrophone(uid: String?) {
        guard uid != microphoneUID else { return }
        microphoneUID = uid
        recorder.microphoneUID = uid
        UserDefaults.standard.set(uid, forKey: SettingsKey.microphone)
    }

    /// The model can change only while nothing else is happening.
    var canChangeModel: Bool {
        switch state {
        case .idle, .needsPermissions, .error: return !isStarting
        case .loadingModel, .recording, .transcribing: return false
        }
    }

    /// Saves the choice and loads the new model. The old model keeps working until the
    /// new one is ready; if the new one fails to load, the old one stays selected.
    func setModel(_ newModel: WhisperModel) {
        guard newModel != model, canChangeModel else { return }
        let previous = model
        model = newModel
        UserDefaults.standard.set(newModel.id, forKey: SettingsKey.model)

        switch state {
        case .idle:
            state = .loadingModel
            Task {
                do {
                    try await loadModel(newModel)
                    lastError = nil
                } catch {
                    lastError = "Could not load \(newModel.title): \(error.localizedDescription)"
                    model = previous
                    UserDefaults.standard.set(previous.id, forKey: SettingsKey.model)
                }
                state = .idle
            }
        case .error:
            start() // the last model failed to load; try again with the new one
        default:
            break // needsPermissions: start() loads the new model once permissions are granted
        }
    }

    // MARK: AI cleanup

    /// Turned on and off in Settings. Off frees the model's memory, unless voice edit uses it.
    func setAICleanup(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: SettingsKey.aiCleanup)
        updateAIModel()
    }

    /// Loads the model when AI cleanup or voice edit wants it, frees it when neither does.
    private func updateAIModel() {
        if wantsAIModel {
            if cleanupStatus == .off { loadCleanupModel() }
        } else {
            cleanupLoad?.cancel()
            cleanupLoad = nil
            cleanupStatus = .off
            Task { await cleaner.unload() }
        }
    }

    func setCleanupModel(_ newModel: CleanupModel) {
        guard newModel != cleanupModel else { return }
        cleanupModel = newModel
        UserDefaults.standard.set(newModel.id, forKey: SettingsKey.cleanupModel)
        if wantsAIModel { loadCleanupModel() }
    }

    /// Loads in the background. Dictation keeps working with the rule-based cleaner meanwhile.
    func loadCleanupModel() {
        let model = cleanupModel
        cleanupLoad?.cancel()
        cleanupStatus = .loading
        cleanupLoad = Task {
            do {
                try await cleaner.load(model, onProgress: { status in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated { self.showCleanupProgress(status, for: model) }
                    }
                })
                guard !Task.isCancelled, model == cleanupModel else { return }
                cleanupStatus = .ready
            } catch {
                guard !Task.isCancelled, model == cleanupModel else { return }
                cleanupStatus = .failed(error.localizedDescription)
            }
        }
    }

    private func showCleanupProgress(_ status: CleanupStatus, for model: CleanupModel) {
        guard model == cleanupModel, wantsAIModel, cleanupStatus != .ready else { return }
        // Whole-percent steps only, so Settings does not redraw hundreds of times.
        if case .downloading(let old) = cleanupStatus, case .downloading(let new) = status,
           Int(old * 100) == Int(new * 100) {
            return
        }
        if cleanupStatus != status { cleanupStatus = status }
    }

    // MARK: Unused models

    /// Downloaded models that are not picked in Settings, for Settings > Storage. nil = not checked yet.
    @Published private(set) var unusedModels: [StoredModel]?
    /// What the last delete did, shown under the button.
    @Published private(set) var storageMessage: String?
    @Published private(set) var isDeletingModels = false

    /// Deleting while a model loads could remove the one that is still in use if the new
    /// one fails, so wait until loading is done.
    var canDeleteModels: Bool {
        guard !isDeletingModels, !isStarting else { return false }
        switch state {
        case .loadingModel, .transcribing: return false
        default: break
        }
        switch cleanupStatus {
        case .downloading, .loading: return false
        default: return true
        }
    }

    /// Where to look and what to keep: the speech and cleanup models picked right now.
    private var storageLayout: ModelStorage.Layout {
        ModelStorage.Layout(
            speechBases: ModelStorage.defaultSpeechBases,
            keepSpeechID: model.id,
            keepSpeechFolder: Transcriber.savedFolder(for: model.id),
            hubCache: ModelStorage.defaultHubCache,
            cleanupModels: CleanupModel.all.compactMap { model in
                model.repoID.map { (title: "AI cleanup: \(model.title)", repo: $0) }
            } + unusedTranslatorModels,
            keepCleanupRepo: cleanupModel.repoID ?? ""
        )
    }

    /// TranslateGemma can be deleted when it is not the picked translator. While it is,
    /// it stays, even with translate mode off (like the picked cleanup model).
    private var unusedTranslatorModels: [(title: String, repo: String)] {
        guard translator != .translateGemma, let repo = CleanupModel.translateGemma.repoID else { return [] }
        return [(title: "Translate: \(CleanupModel.translateGemma.title)", repo: repo)]
    }

    /// "Large v3 (626 MB)" for a folder of a model in the list, the folder name otherwise.
    nonisolated private static func speechTitle(forFolder name: String) -> String {
        let known = WhisperModel.all.first { ModelStorage.isFolder(name, for: $0.id) }
        return known.map { "Speech: \($0.title)" } ?? "Speech: \(name)"
    }

    /// Looks for unused models in the background. Settings calls it when it opens and
    /// whenever a model finished loading.
    func refreshUnusedModels() {
        let layout = storageLayout
        Task {
            let found = await Task.detached(priority: .utility) {
                ModelStorage.unusedModels(in: layout, titleForSpeechFolder: Self.speechTitle(forFolder:))
            }.value
            // The picks can change while the scan runs; then the next refresh is the right one.
            guard layout.keepSpeechID == model.id, layout.keepCleanupRepo == (cleanupModel.repoID ?? "") else { return }
            unusedModels = found
        }
    }

    /// Deletes every model that is not picked in Settings. The list is made again right
    /// before deleting, so a model picked a moment ago is never removed.
    func deleteUnusedModels() {
        guard canDeleteModels else { return }
        isDeletingModels = true
        storageMessage = nil
        let layout = storageLayout
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                let models = ModelStorage.unusedModels(in: layout, titleForSpeechFolder: Self.speechTitle(forFolder:))
                return ModelStorage.delete(models)
            }.value
            Transcriber.forgetMissingFolders()
            if result.failures.isEmpty {
                storageMessage = "Freed \(ModelStorage.format(result.freed))."
            } else {
                storageMessage = "Freed \(ModelStorage.format(result.freed)). Could not delete: "
                    + result.failures.joined(separator: "; ")
            }
            isDeletingModels = false
            refreshUnusedModels()
        }
    }

    // MARK: Model loading

    private func loadModel(_ model: WhisperModel) async throws {
        loadPhase = .preparing
        // WhisperKit reports progress from a background thread, often. DispatchQueue.main
        // keeps the updates in order, so a late "downloading" never replaces "preparing".
        try await transcriber.load(model: model.id, onPhase: { phase in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.showLoadPhase(phase) }
            }
        })
    }

    private func showLoadPhase(_ phase: ModelLoadPhase) {
        guard state == .loadingModel else { return }
        // Publish whole-percent steps only, so the menu and Settings do not redraw hundreds of times.
        if case .downloading(let old) = loadPhase, case .downloading(let new) = phase,
           Int(old * 100) == Int(new * 100) {
            return
        }
        loadPhase = phase
    }

    // MARK: Recording

    /// A press of the push-to-talk key or the voice edit key.
    private func keyPressed(_ role: HotkeyRole) {
        switch (state, recordingMode) {
        case (.idle, _):
            switch role {
            case .edit:
                beginEdit()
            case .translate:
                beginTranslate()
            case .dictate:
                isEditing = false
                isTranslating = false
                beginRecording()
            }
        case (.recording, .pendingLock):
            // Second tap: hands-free. The recording that started with the first tap goes on.
            pendingLockTimer?.cancel()
            recordingMode = .locked
            hotkey.watchesEscape = true
            if playsSounds { DictationSound.lock.play() }
        case (.recording, .locked):
            finishRecording() // a press of either key ends hands-free dictation
        default:
            break
        }
    }

    /// A release of the push-to-talk key.
    private func keyReleased() {
        guard state == .recording, recordingMode == .holding else { return }

        // A quick tap (shorter than 0.3 s) is not a dictation. It may be the first half
        // of a double tap, so keep recording a moment and wait for a second press.
        guard Date().timeIntervalSince(recordingStart) > 0.3 else {
            guard handsFreeEnabled else {
                discardRecording()
                return
            }
            recordingMode = .pendingLock
            pendingLockTimer = Task {
                try? await Task.sleep(for: Self.doubleTapWindow)
                guard !Task.isCancelled, state == .recording, recordingMode == .pendingLock else { return }
                discardRecording()
            }
            return
        }
        finishRecording()
    }

    private func beginRecording() {
        guard state == .idle else { return }
        recordingID = UUID()
        clearNotice()
        targetBundleID = AppStyles.frontmostBundleID
        targetAppName = NSWorkspace.shared.frontmostApplication?.localizedName
        recordingMode = .holding
        levels.reset() // no leftover waveform from last time
        // Runs on the audio thread, so hop to the main actor.
        recorder.onLevel = { @Sendable [weak self] level in
            Task { @MainActor in
                guard let self, self.state == .recording else { return }
                self.levels.push(level)
            }
        }
        do {
            try recorder.start()
        } catch {
            lastError = "Microphone error: \(error.localizedDescription)"
            isEditing = false
            isTranslating = false
            return
        }
        playedStartSound = playsSounds && startSound != .off
        if playedStartSound { DictationSound.start(startSound).play() }
        lastError = nil
        recordingStart = Date()
        state = .recording
        startStreaming()
        pill.show(controller: self)
    }

    /// Streaming transcription, if it is on. Dictation only: a voice edit instruction is
    /// short, and translate mode transcribes in another language.
    private func startStreaming() {
        streaming?.cancel()
        streaming = nil
        liveText.reset()
        guard streamingEnabled, !isEditing, !isTranslating else { return }
        let session = StreamingSession(transcriber: transcriber,
                                       hints: dictationHints,
                                       live: liveText,
                                       skip: playedStartSound ? Self.startSoundSamples : 0,
                                       samplesFrom: { [recorder] start in recorder.samples(from: start) })
        streaming = session
        session.start()
    }

    private func stopStreaming() {
        streaming?.cancel()
        streaming = nil
    }

    /// Stops the recorder without a sound: an accidental tap.
    private func discardRecording() {
        guard state == .recording else { return }
        _ = recorder.stop()
        stopStreaming()
        endHandsFree()
        endModes()
        state = .idle
        pill.hide()
    }

    private func endHandsFree() {
        pendingLockTimer?.cancel()
        pendingLockTimer = nil
        hotkey.watchesEscape = false
        recordingMode = .holding
    }

    private func finishRecording() {
        guard state == .recording else { return }
        let recorded = recorder.stop()
        let stopped = Date()
        var samples = recorded
        endHandsFree()
        let session = streaming
        streaming = nil

        if playsSounds { DictationSound.stop(stopSound).play() }
        if playedStartSound {
            samples = Array(samples.dropFirst(Self.startSoundSamples))
        }
        if isEditing {
            session?.cancel()
            finishEdit(samples)
            return
        }
        if isTranslating {
            session?.cancel()
            finishTranslate(samples, stopped: stopped)
            return
        }
        let useVoiceCommands = voiceCommandsEnabled
        let hints = dictationHints
        let useAI = aiCleanupEnabled && cleanupStatus == .ready
        let style = appStylesEnabled ? AppStyles.style(for: targetBundleID) : AppStyles.neutral

        isPolishing = false
        state = .transcribing
        Task {
            do {
                // Streaming already has most of the text; it gets the whole recording and
                // skips the start sound itself.
                let raw: String
                if let session {
                    raw = try await session.finish(recorded)
                } else {
                    raw = try await transcriber.transcribe(samples, hints: hints)
                }
                // Order matters: the cleaner squashes line breaks, so voice commands come after
                // it. The AI sees the line breaks and keeps them. The dictionary comes last so
                // its spelling wins ("iPhone", not "IPhone").
                var text = Cleaner.basic(raw)
                var pressEnter = false
                if useVoiceCommands {
                    let commands = VoiceCommands.apply(text)
                    text = commands.text
                    pressEnter = commands.pressEnter
                }
                if useAI, !text.isEmpty {
                    isPolishing = true
                    text = await cleaner.clean(text, style: style)
                }
                text = dictionary.apply(to: text)
                if !text.isEmpty {
                    TextInserter.insert(text)
                    history.add(text)
                    countInStats(text, stopped: stopped)
                }
                // "... press enter": send the chat message, after the paste has landed.
                if pressEnter { TextInserter.pressReturn(afterPaste: !text.isEmpty) }
            } catch {
                // Keep the app usable: report the problem and go back to idle.
                lastError = "Transcription failed: \(error.localizedDescription)"
            }
            isPolishing = false
            state = .idle
            pill.hide()
        }
    }

    /// Esc while holding the key (with the cancel sound), or another key pressed while
    /// holding it, which means it was a shortcut like Option+arrow (quietly).
    private func cancelRecording(quietly: Bool) {
        guard state == .recording else { return }
        _ = recorder.stop()
        stopStreaming()
        endHandsFree()
        endModes()
        state = .idle
        pill.hide()
        if !quietly, playsSounds { DictationSound.cancel.play() }
    }

    // MARK: Voice edit

    /// The edit key was pressed: record the instruction, and meanwhile read the selection.
    private func beginEdit() {
        guard voiceEditEnabled else { return }
        switch cleanupStatus {
        case .ready:
            break
        case .failed:
            showNotice("AI model did not load")
            return
        default:
            showNotice("AI model is still loading")
            return
        }

        isEditing = true
        beginRecording()
        guard state == .recording else { return } // the mic failed

        let id = recordingID
        let task = Task { await TextInserter.selectedText() }
        selectionTask = task
        Task {
            let selection = await task.value
            // Nothing to edit: stop now instead of after you have spoken.
            guard selection == nil, state == .recording, recordingID == id else { return }
            cancelRecording(quietly: false)
            showNotice("Select some text first")
        }
    }

    private func endEdit() {
        isEditing = false
        selectionTask?.cancel()
        selectionTask = nil
    }

    /// Back to plain dictation, after a voice edit or a translation was cancelled.
    private func endModes() {
        endEdit()
        isTranslating = false
    }

    /// Transcribes the instruction, has the AI model rewrite the selection, and pastes the
    /// result over it. If you switched apps meanwhile, the result goes on the clipboard instead.
    private func finishEdit(_ samples: [Float]) {
        let selectionTask = self.selectionTask
        let app = targetBundleID
        let hints = dictionaryHintsEnabled ? dictionary.hintWords : []

        isPolishing = false
        state = .transcribing
        Task {
            var notice: String?
            if let selection = await selectionTask?.value, selection.count > VoiceEdit.maxSelectionLength {
                notice = "Selection is too long to edit"
            } else if let selection = await selectionTask?.value {
                do {
                    let raw = try await transcriber.transcribe(samples, hints: hints)
                    let instruction = dictionary.apply(to: Cleaner.basic(raw))
                    if instruction.isEmpty {
                        notice = "Did not hear an instruction"
                    } else {
                        isPolishing = true
                        if let edited = await cleaner.edit(selection, instruction: instruction) {
                            if edited == selection {
                                notice = "Nothing to change"
                            } else if AppStyles.frontmostBundleID == app {
                                TextInserter.insert(edited) // replaces the selection
                                history.add(edited)
                            } else {
                                TextInserter.copy(edited)
                                history.add(edited)
                                notice = "Edit copied. Paste with Cmd+V"
                            }
                        } else {
                            notice = "Could not edit that, try again"
                        }
                    }
                } catch {
                    lastError = "Transcription failed: \(error.localizedDescription)"
                }
            } else {
                notice = "Select some text first"
            }
            isPolishing = false
            endEdit()
            state = .idle
            if let notice {
                showNotice(notice)
            } else {
                pill.hide()
            }
        }
    }

    // MARK: Translate mode

    /// The translate key was pressed: check that the models can do it, then record.
    private func beginTranslate() {
        guard translateEnabled else { return }
        guard Translation.canHear(spoken: translateSpoken, model: model) else {
            showNotice("Translating needs a Large speech model")
            return
        }
        if translatesWith != nil {
            switch activeTranslatorStatus {
            case .ready:
                break
            case .failed:
                showNotice("Translation model did not load")
                return
            default:
                showNotice("Translation model is still loading")
                return
            }
        }

        isEditing = false
        isTranslating = true
        beginRecording()
        if state == .recording, translatesWith == .translateGemma { wakeTranslator() }
    }

    /// Writes down what was said in its own language, translates it unless it already is
    /// in the target language, and pastes it. No voice commands or AI cleanup: both are
    /// made for English dictation. The dictionary still applies.
    private func finishTranslate(_ samples: [Float], stopped: Date) {
        let spoken = translateSpoken == Translation.autoDetect ? nil : translateSpoken
        let target = translateTarget
        let engine = translator == .translateGemma ? translationModel : cleaner
        let wake = translatorWake

        isPolishing = false
        state = .transcribing
        Task {
            var notice: String?
            do {
                let heard = try await transcriber.transcribe(anyLanguage: samples, language: spoken)
                var text = Cleaner.basic(heard.text)
                #if DEBUG
                print("Verbly translate: Whisper heard [\(heard.language ?? "?")] \(text)")
                #endif
                if !text.isEmpty, Translation.needsTranslation(heard: heard.language, target: target) {
                    isPolishing = true
                    await wake?.value // a parked TranslateGemma, loading since you pressed the key
                    let source = heard.language ?? Translation.english.code
                    for step in Translation.steps(from: source, to: target) {
                        guard let translated = await engine.translate(text, from: step.from, to: step.to) else {
                            text = ""
                            notice = "Could not translate that, try again"
                            break
                        }
                        #if DEBUG
                        print("Verbly translate: \(step.from) > \(step.to) with \(translator.title): \(translated)")
                        #endif
                        text = translated
                    }
                }
                text = dictionary.apply(to: text)
                if !text.isEmpty {
                    TextInserter.insert(text)
                    history.add(text)
                    countInStats(text, stopped: stopped)
                }
            } catch {
                lastError = "Transcription failed: \(error.localizedDescription)"
            }
            isPolishing = false
            isTranslating = false
            if translator == .translateGemma { scheduleTranslatorPark() }
            state = .idle
            if let notice {
                showNotice(notice)
            } else {
                pill.hide()
            }
        }
    }

    /// The symbol the pill and the menu show for the current mode: a pencil for a voice
    /// edit, a globe for a translation, none for dictation.
    var modeSymbol: String? {
        if isEditing { return "pencil" }
        if isTranslating { return "globe" }
        return nil
    }

    /// The key that started the current recording.
    var activeKey: PushToTalkKey {
        key(for: isEditing ? .edit : isTranslating ? .translate : .dictate)
    }

    /// Shows a short message in the pill for a moment.
    private func showNotice(_ text: String) {
        noticeTimer?.cancel()
        pillNotice = text
        pill.show(controller: self)
        noticeTimer = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            pillNotice = nil
            if state == .idle { pill.hide() }
        }
    }

    private func clearNotice() {
        noticeTimer?.cancel()
        noticeTimer = nil
        pillNotice = nil
    }

    // MARK: Stats

    /// Adds a dictation or translation that was just typed to the stats. Voice edits are not
    /// counted: they rewrite text that is already there, so there is no typing to compare with.
    private func countInStats(_ text: String, stopped: Date) {
        guard UserDefaults.standard.bool(forKey: SettingsKey.countStats) else { return }
        stats.record(text,
                     speaking: stopped.timeIntervalSince(recordingStart),
                     waiting: Date().timeIntervalSince(stopped),
                     appID: targetBundleID, appName: targetAppName)
    }

    // MARK: History

    /// Puts an earlier dictation on the clipboard, to paste it with Cmd+V.
    func copyToClipboard(_ dictation: Dictation) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(dictation.text, forType: .string)
    }

    func clearHistory() {
        history.clear()
    }
}

/// The last 24 loudness values (0...1), newest last.
@MainActor
final class AudioLevels: ObservableObject {
    @Published private(set) var values: [Float] = Array(repeating: 0, count: 24)

    func push(_ level: Float) {
        values.removeFirst()
        values.append(level)
    }

    func reset() {
        values = Array(repeating: 0, count: values.count)
    }
}
