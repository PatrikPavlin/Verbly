import AppKit
import SwiftUI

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

    /// The push-to-talk key. Right Option by default.
    let pushToTalkKey: PushToTalkKey = .rightOption

    /// Live mic loudness for the waveform. A separate object, so 20 level updates per
    /// second redraw only the pill and not the whole menu bar menu.
    let levels = AudioLevels()

    private let hotkey = HotkeyMonitor()
    private let recorder = AudioRecorder()
    private let transcriber = Transcriber(modelName: "base.en") // "large-v3-v20240930_626MB" for release
    private let pill = PillWindow()
    private var recordingStart = Date()
    private var isStarting = false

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
                try await transcriber.load() // does nothing if the model is already loaded
            } catch {
                state = .error("Model failed to load: \(error.localizedDescription)")
                return
            }

            hotkey.key = pushToTalkKey
            hotkey.onPress   = { [weak self] in self?.beginRecording() }
            hotkey.onRelease = { [weak self] in self?.endRecording() }

            // If this fails right after granting Input Monitoring, quit and reopen the app once.
            guard hotkey.start() else {
                state = .needsPermissions
                return
            }

            state = .idle
        }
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
        lastError = nil
        recordingStart = Date()
        state = .recording
        pill.show(controller: self)
    }

    private func endRecording() {
        guard state == .recording else { return }
        let samples = recorder.stop()

        // Ignore accidental taps (shorter than 0.3 s).
        guard Date().timeIntervalSince(recordingStart) > 0.3 else {
            state = .idle
            pill.hide()
            return
        }

        state = .transcribing
        Task {
            do {
                let raw  = try await transcriber.transcribe(samples)
                let text = Cleaner.basic(raw)
                if !text.isEmpty { TextInserter.insert(text) }
            } catch {
                // Keep the app usable: report the problem and go back to idle.
                lastError = "Transcription failed: \(error.localizedDescription)"
            }
            state = .idle
            pill.hide()
        }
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
