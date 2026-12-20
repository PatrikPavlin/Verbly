import AppKit
import SwiftUI

/// UserDefaults keys for the saved settings. Settings reads some of them with @AppStorage.
enum SettingsKey {
    static let pushToTalkKey = "pushToTalkKey"
    static let model = "model"
    static let playSounds = "playSounds"       // on by default
    static let voiceCommands = "voiceCommands" // on by default
}

/// The state machine that wires everything together:
///
///     loadingModel → idle ⇄ recording → transcribing → idle
///                      └── needsPermissions / error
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

    /// Words Whisper gets wrong and what to type instead. Edited in Settings > Dictionary.
    let dictionary = CustomDictionary()
    /// The last 20 dictations, for Recent Dictations in the menu. Memory only.
    @Published private(set) var history = DictationHistory()

    /// Live mic loudness for the waveform. A separate object, so 20 level updates per
    /// second redraw only the pill and not the whole menu bar menu.
    let levels = AudioLevels()

    private let hotkey = HotkeyMonitor()
    private let recorder = AudioRecorder()
    private let transcriber = Transcriber()
    private let pill = PillWindow()
    private let settingsWindow = SettingsWindow()
    private var recordingStart = Date()
    private var isStarting = false

    /// The start sound is short, but the mic can pick it up from the speakers. Its 0.15 s
    /// (16 kHz) are dropped from the recording, or a near-silent press could make Whisper
    /// invent text ("Thank you.") instead of being skipped as silence.
    private static let startSoundSamples = 2_400

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [SettingsKey.playSounds: true, SettingsKey.voiceCommands: true])
        pushToTalkKey = PushToTalkKey.with(id: defaults.string(forKey: SettingsKey.pushToTalkKey)) ?? .rightOption
        model = WhisperModel.with(id: defaults.string(forKey: SettingsKey.model)) ?? .default
    }

    private var playsSounds: Bool { UserDefaults.standard.bool(forKey: SettingsKey.playSounds) }
    private var voiceCommandsEnabled: Bool { UserDefaults.standard.bool(forKey: SettingsKey.voiceCommands) }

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

        Task {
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
            hotkey.onPress    = { [weak self] in self?.beginRecording() }
            hotkey.onRelease  = { [weak self] in self?.endRecording() }
            hotkey.onCancel   = { [weak self] in self?.cancelRecording(quietly: false) }
            hotkey.onOtherKey = { [weak self] in self?.cancelRecording(quietly: true) }

            // If this fails right after granting Input Monitoring, quit and reopen the app once.
            guard hotkey.start() else {
                state = .needsPermissions
                return
            }

            state = .idle
        }
    }

    // MARK: Settings

    func openSettings() {
        settingsWindow.show(controller: self)
    }

    /// Takes effect right away: the next key press uses the new key.
    func setPushToTalkKey(_ key: PushToTalkKey) {
        guard key != pushToTalkKey, state != .recording else { return }
        pushToTalkKey = key
        hotkey.key = key
        UserDefaults.standard.set(key.id, forKey: SettingsKey.pushToTalkKey)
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

    private func beginRecording() {
        guard state == .idle else { return }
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
            return
        }
        if playsSounds { DictationSound.start.play() }
        lastError = nil
        recordingStart = Date()
        state = .recording
        pill.show(controller: self)
    }

    private func endRecording() {
        guard state == .recording else { return }
        var samples = recorder.stop()

        // Ignore accidental taps (shorter than 0.3 s), without a stop sound.
        guard Date().timeIntervalSince(recordingStart) > 0.3 else {
            state = .idle
            pill.hide()
            return
        }

        if playsSounds {
            DictationSound.stop.play()
            samples = Array(samples.dropFirst(Self.startSoundSamples))
        }
        let useVoiceCommands = voiceCommandsEnabled

        state = .transcribing
        Task {
            do {
                let raw = try await transcriber.transcribe(samples)
                // Order matters: the cleaner squashes line breaks, so voice commands come after
                // it, and the dictionary comes last so its spelling wins ("iPhone", not "IPhone").
                var text = Cleaner.basic(raw)
                if useVoiceCommands { text = VoiceCommands.apply(text) }
                text = dictionary.apply(to: text)
                if !text.isEmpty {
                    TextInserter.insert(text)
                    history.add(text)
                }
            } catch {
                // Keep the app usable: report the problem and go back to idle.
                lastError = "Transcription failed: \(error.localizedDescription)"
            }
            state = .idle
            pill.hide()
        }
    }

    /// Esc while holding the key (with the cancel sound), or another key pressed while
    /// holding it, which means it was a shortcut like Option+arrow (quietly).
    private func cancelRecording(quietly: Bool) {
        guard state == .recording else { return }
        _ = recorder.stop()
        state = .idle
        pill.hide()
        if !quietly, playsSounds { DictationSound.cancel.play() }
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
