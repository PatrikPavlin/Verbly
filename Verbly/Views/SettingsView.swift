import ServiceManagement
import SwiftUI

/// Settings, in two tabs: General (mic, key, AI cleanup, voice edit, model, launch at login) and Dictionary.
struct SettingsView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var microphones: Microphones
    @ObservedObject private var updater = AppUpdater.shared

    init(controller: DictationController) {
        self.controller = controller
        _microphones = ObservedObject(wrappedValue: controller.microphones)
    }

    /// Read from macOS (SMAppService), which is the real source of truth.
    @State private var launchAtLogin = false
    @State private var loginItemStatus: SMAppService.Status = .notRegistered
    @State private var loginItemError: String?

    @AppStorage(SettingsKey.playSounds) private var playSounds = true
    @AppStorage(SettingsKey.startSound) private var startSound = StartSound.default.id
    @AppStorage(SettingsKey.stopSound) private var stopSound = StopSound.default.id
    @AppStorage(SettingsKey.voiceCommands) private var voiceCommands = true
    @AppStorage(SettingsKey.appStyles) private var appStyles = true
    @AppStorage(SettingsKey.handsFree) private var handsFree = true
    @AppStorage(SettingsKey.aiCleanup) private var aiCleanup = true
    @AppStorage(SettingsKey.streaming) private var streaming = false

    var body: some View {
        TabView {
            general
                .tabItem { Label("General", systemImage: "gearshape") }
            DictionarySettingsView(dictionary: controller.dictionary)
                .tabItem { Label("Dictionary", systemImage: "character.book.closed") }
        }
        .frame(width: 480, height: 640)
    }

    /// Shown under "All voice commands". The rules are in VoiceCommands.swift.
    private struct VoiceCommandHelp {
        let say: String
        let result: String
    }

    private static let voiceCommandList: [VoiceCommandHelp] = [
        .init(say: "new line, new paragraph", result: "line break, blank line"),
        .init(say: "period (full stop), comma", result: ".  ,"),
        .init(say: "question mark, exclamation mark", result: "?  !"),
        .init(say: "colon, semicolon, dash, dot dot dot", result: ":  ;  —  ..."),
        .init(say: "open quote … close quote", result: "\"…\""),
        .init(say: "open paren … close paren", result: "(…)"),
        .init(say: "scratch that", result: "deletes the sentence before it"),
        .init(say: "press enter (at the end)", result: "pastes, then presses Return"),
    ]

    private var general: some View {
        Form {
            Section("Dictation") {
                microphonePicker

                Picker("Push-to-talk key", selection: keyBinding) {
                    ForEach(PushToTalkKey.all, id: \.id) { key in
                        Text(key.name).tag(key.id)
                    }
                }
                .disabled(controller.state == .recording)

                if controller.pushToTalkKey == .fn {
                    Text("Also set System Settings > Keyboard > \"Press 🌐 key to\" > Do Nothing, or Fn opens the emoji picker too.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("Press Esc while holding the key to cancel. Pressing any other key (a shortcut such as Option+arrow) cancels quietly.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Double-tap for hands-free", isOn: $handsFree)
                Text("Double-tap the key to keep listening without holding it. Press it again to stop.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Play sounds", isOn: $playSounds)
                if playSounds {
                    Picker("Start sound", selection: $startSound) {
                        ForEach(StartSound.allCases) { sound in
                            Text(sound.title).tag(sound.id)
                        }
                    }
                    // Play the new choice, so you hear it while picking.
                    .onChange(of: startSound) {
                        DictationSound.start(StartSound.with(id: startSound) ?? .default).play()
                    }
                    Picker("Stop sound", selection: $stopSound) {
                        ForEach(StopSound.allCases) { sound in
                            Text(sound.title).tag(sound.id)
                        }
                    }
                    .onChange(of: stopSound) {
                        DictationSound.stop(StopSound.with(id: stopSound) ?? .default).play()
                    }
                    Text("Start plays when you press the key, stop when the recording ends. You hear each sound as you pick it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Voice commands", isOn: $voiceCommands)
                Text("Say \"new line\", \"comma\", \"scratch that\" or \"press enter\". Turn off if you need to type those words.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if voiceCommands {
                    DisclosureGroup("All voice commands") {
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                            ForEach(Self.voiceCommandList, id: \.say) { command in
                                GridRow {
                                    Text(command.say)
                                    Text(command.result).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .font(.caption)
                        .padding(.vertical, 4)
                    }
                }
            }

            Section("AI cleanup") {
                Toggle("Clean up with AI", isOn: aiCleanupBinding)
                Text("A small language model on your Mac removes filler words and false starts and fixes punctuation. It never answers what you say, and nothing leaves your Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                // Voice edit uses the same model, so the picker stays while either is on.
                if aiCleanup || controller.voiceEditEnabled {
                    Picker("Model", selection: cleanupModelBinding) {
                        ForEach(CleanupModel.all) { model in
                            Text(model.title).tag(model.id)
                        }
                    }
                    cleanupStatusView
                }

                if aiCleanup {
                    Toggle("Match the app's style", isOn: $appStyles)
                    Text("Casual in Messages and Slack, polite in Mail, exact code names in Xcode and Terminal.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Voice edit") {
                Toggle("Edit selected text by voice", isOn: voiceEditBinding)
                Text("Select text in any app, hold the edit key and say what to change: \"make it shorter\", \"more formal\", \"turn this into bullet points\", \"translate to Spanish\". The AI model above rewrites it in place, on your Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if controller.voiceEditEnabled {
                    Picker("Edit key", selection: editKeyBinding) {
                        ForEach(PushToTalkKey.all, id: \.id) { key in
                            Text(key.name).tag(key.id)
                        }
                    }
                    .disabled(controller.state == .recording)
                    Text("Picking the push-to-talk key swaps the two. Double-tap for hands-free and Esc to cancel work here too. Undo with Cmd+Z.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if controller.voiceEditKey == .fn {
                        Text("Also set System Settings > Keyboard > \"Press 🌐 key to\" > Do Nothing, or Fn opens the emoji picker too.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Speech model") {
                Picker("Model", selection: modelBinding) {
                    ForEach(WhisperModel.all) { model in
                        Text(model.title).tag(model.id)
                    }
                }
                .disabled(!controller.canChangeModel)

                if controller.state == .loadingModel {
                    loadProgress
                } else {
                    Text(controller.model.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Streaming transcription", isOn: $streaming)
                    .disabled(controller.state == .recording)
                Text("Shows the words in the pill while you speak, and pastes almost right away when you let go. Voice commands, AI cleanup and the dictionary still run at the end. Uses more battery while you dictate, most with the large models.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let error = controller.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            storageSection

            updatesSection

            Section("General") {
                Toggle("Launch Verbly at login", isOn: loginBinding)

                if loginItemStatus == .requiresApproval {
                    HStack {
                        Text("Approve Verbly in System Settings > General > Login Items.")
                            .font(.caption)
                        Spacer()
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            refreshLoginItem()
            controller.refreshUnusedModels()
        }
        // A model that finished loading can make the one before it unused.
        .onChange(of: controller.state) {
            if controller.state == .idle { controller.refreshUnusedModels() }
        }
        .onChange(of: controller.cleanupStatus) {
            if controller.cleanupStatus == .ready { controller.refreshUnusedModels() }
        }
    }

    // MARK: Updates

    private var updatesSection: some View {
        Section("Updates") {
            LabeledContent("Version", value: updater.currentVersion)
            if let reason = updater.unavailableReason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecks)
                Toggle("Download and install updates automatically", isOn: $updater.automaticallyDownloads)
                    .disabled(!updater.automaticallyChecks)
                HStack {
                    if let lastCheck = updater.lastCheck {
                        Text("Last checked \(lastCheck.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Now") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                }
                Text("Updates come from Verbly's GitHub releases and are checked against Verbly's signature before they install. Your settings, dictionary and models stay.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Storage

    @State private var confirmDelete = false

    /// Models downloaded before and not picked any more, with a button to delete them.
    private var storageSection: some View {
        Section("Storage") {
            if let unused = controller.unusedModels {
                if unused.isEmpty {
                    Text("No unused models. Verbly keeps only the speech and AI cleanup models picked above.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(unused) { model in
                        LabeledContent(model.title, value: model.size)
                    }
                    Button("Delete Unused Models (\(ModelStorage.format(unusedBytes)))", role: .destructive) {
                        confirmDelete = true
                    }
                    .disabled(!controller.canDeleteModels)
                    .confirmationDialog("Delete \(unused.count == 1 ? "1 unused model" : "\(unused.count) unused models")?",
                                        isPresented: $confirmDelete) {
                        Button("Delete (\(ModelStorage.format(unusedBytes)))", role: .destructive) {
                            controller.deleteUnusedModels()
                        }
                    } message: {
                        Text("The models picked above stay. If you pick a deleted model again later, Verbly downloads it again.")
                    }
                    Text(controller.canDeleteModels
                         ? "Models you tried and no longer use. The ones picked above are kept."
                         : "Wait until the model has finished loading.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Looking for unused models…")
                }
                .font(.caption)
            }

            if controller.isDeletingModels {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Deleting…")
                }
                .font(.caption)
            } else if let message = controller.storageMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var unusedBytes: Int64 {
        controller.unusedModels?.reduce(0) { $0 + $1.bytes } ?? 0
    }

    // MARK: Microphone

    /// "" stands for the macOS default input, so the picker needs no optional tag.
    private var microphonePicker: some View {
        let chosen = controller.microphoneUID
        let chosenIsConnected = chosen == nil || microphones.all.contains { $0.uid == chosen }
        return Group {
            Picker("Microphone", selection: microphoneBinding) {
                Text(defaultMicrophoneTitle).tag("")
                if !microphones.all.isEmpty { Divider() }
                ForEach(microphones.all) { mic in
                    Text(mic.name).tag(mic.uid)
                }
                if let chosen, !chosenIsConnected {
                    Text("Chosen mic (not connected)").tag(chosen)
                }
            }
            .disabled(controller.state == .recording)

            if !chosenIsConnected {
                Text("That mic is not connected, so Verbly uses the macOS default input until it is back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var defaultMicrophoneTitle: String {
        if let name = microphones.defaultName {
            return "System default (\(name))"
        }
        return "System default"
    }

    private var microphoneBinding: Binding<String> {
        Binding(
            get: { controller.microphoneUID ?? "" },
            set: { controller.setMicrophone(uid: $0.isEmpty ? nil : $0) }
        )
    }

    @ViewBuilder
    private var loadProgress: some View {
        switch controller.loadPhase {
        case .downloading(let fraction):
            ProgressView(value: fraction) {
                Text("Downloading \(controller.model.title)")
            } currentValueLabel: {
                Text("\(Int(fraction * 100))%")
            }
            .font(.caption)
        case .preparing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Preparing the model for the Neural Engine. The first time can take a few minutes.")
            }
            .font(.caption)
        }
    }

    @ViewBuilder
    private var cleanupStatusView: some View {
        switch controller.cleanupStatus {
        case .off:
            EmptyView()
        case .downloading(let fraction):
            ProgressView(value: fraction) {
                Text("Downloading \(controller.cleanupModel.title)")
            } currentValueLabel: {
                Text("\(Int(fraction * 100))%")
            }
            .font(.caption)
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading the model. Dictation works meanwhile, without AI cleanup or voice edit.")
            }
            .font(.caption)
        case .ready:
            Label(controller.cleanupModel.detail, systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failed(let message):
            HStack {
                Text("Could not load the model: \(message)")
                    .foregroundStyle(.red)
                Spacer()
                Button("Try Again") { controller.loadCleanupModel() }
            }
            .font(.caption)
        }
    }

    // MARK: Bindings that go through the controller, so changes are saved and applied

    private var aiCleanupBinding: Binding<Bool> {
        Binding(
            get: { aiCleanup },
            set: { controller.setAICleanup($0) } // saves it, which updates @AppStorage too
        )
    }

    private var voiceEditBinding: Binding<Bool> {
        Binding(
            get: { controller.voiceEditEnabled },
            set: { controller.setVoiceEdit($0) }
        )
    }

    private var editKeyBinding: Binding<String> {
        Binding(
            get: { controller.voiceEditKey.id },
            set: { id in
                if let key = PushToTalkKey.with(id: id) { controller.setVoiceEditKey(key) }
            }
        )
    }

    private var cleanupModelBinding: Binding<String> {
        Binding(
            get: { controller.cleanupModel.id },
            set: { id in
                if let model = CleanupModel.with(id: id) { controller.setCleanupModel(model) }
            }
        )
    }

    private var keyBinding: Binding<String> {
        Binding(
            get: { controller.pushToTalkKey.id },
            set: { id in
                if let key = PushToTalkKey.with(id: id) { controller.setPushToTalkKey(key) }
            }
        )
    }

    private var modelBinding: Binding<String> {
        Binding(
            get: { controller.model.id },
            set: { id in
                if let model = WhisperModel.with(id: id) { controller.setModel(model) }
            }
        )
    }

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { launchAtLogin },
            set: { setLaunchAtLogin($0) }
        )
    }

    // MARK: Launch at login

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginItemError = nil
        } catch {
            loginItemError = "Could not change the login item: \(error.localizedDescription)"
        }
        refreshLoginItem()
    }

    private func refreshLoginItem() {
        loginItemStatus = SMAppService.mainApp.status
        launchAtLogin = loginItemStatus == .enabled || loginItemStatus == .requiresApproval
    }
}

/// Settings > Dictionary: words Whisper keeps getting wrong and what to type instead.
struct DictionarySettingsView: View {
    @ObservedObject var dictionary: CustomDictionary
    @AppStorage(SettingsKey.dictionaryHints) private var dictionaryHints = true

    var body: some View {
        Form {
            Section {
                Toggle("Teach Whisper these words", isOn: $dictionaryHints)
                Text("Whisper hears the \"Verbly types\" words as a hint before each dictation, so it spells them right more often. To only teach a word, leave \"Whisper writes\" empty.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if dictionary.entries.isEmpty {
                    Text("No words yet. Click Add Word, then type what Whisper writes and what you want instead, for example \"cooper netties\" → \"Kubernetes\".")
                        .foregroundStyle(.secondary)
                }

                ForEach($dictionary.entries) { $entry in
                    HStack(spacing: 8) {
                        TextField("Whisper writes", text: $entry.heard, prompt: Text("(optional)"))
                        Image(systemName: "arrow.right")
                            .foregroundStyle(.secondary)
                        TextField("Verbly types", text: $entry.replacement, prompt: Text("SwiftUI"))
                        Button {
                            dictionary.removeEntry(entry.id)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove this word")
                    }
                    .labelsHidden()
                }

                Button("Add Word") { dictionary.addEntry() }
            } header: {
                Text("Custom dictionary")
            } footer: {
                Text("For names, brands and code terms. Matches whole words in any letter case. Leave the right side empty to delete a word, or the left side empty to only teach Whisper the spelling.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
