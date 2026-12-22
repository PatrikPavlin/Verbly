import ServiceManagement
import SwiftUI

/// The parts of Settings, in the order of the sidebar.
enum SettingsPane: String, CaseIterable, Identifiable {
    case dictation, commands, cleanup, voiceEdit, translate, speech, dictionary, stats, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dictation:  return "Dictation"
        case .commands:   return "Voice commands"
        case .cleanup:    return "AI cleanup"
        case .voiceEdit:  return "Voice edit"
        case .translate:  return "Translate"
        case .speech:     return "Speech model"
        case .dictionary: return "Dictionary"
        case .stats:      return "Stats"
        case .general:    return "General"
        }
    }

    var symbol: String {
        switch self {
        case .dictation:  return "waveform"
        case .commands:   return "text.bubble"
        case .cleanup:    return "sparkles"
        case .voiceEdit:  return "pencil.line"
        case .translate:  return "globe"
        case .speech:     return "cpu"
        case .dictionary: return "character.book.closed"
        case .stats:      return "chart.bar.fill"
        case .general:    return "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .dictation:  return "Your mic, the key you hold and the sounds you hear."
        case .commands:   return "Punctuation and editing by voice while you dictate."
        case .cleanup:    return "A small language model that tidies what you said, on your Mac."
        case .voiceEdit:  return "Select text anywhere and say how to change it."
        case .translate:  return "Speak one language, and Verbly types another."
        case .speech:     return "The Whisper model that turns your voice into text."
        case .dictionary: return "Names and words Whisper keeps getting wrong."
        case .stats:      return "What you dictated, and the time it saved you."
        case .general:    return "Login, storage and updates."
        }
    }
}

/// Settings: a glass sidebar on the left and the chosen part on the right, in cards.
struct SettingsView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var microphones: Microphones
    @ObservedObject private var updater = AppUpdater.shared

    init(controller: DictationController) {
        self.controller = controller
        _microphones = ObservedObject(wrappedValue: controller.microphones)
    }

    @State private var pane: SettingsPane = .dictation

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
        HStack(spacing: 0) {
            SettingsSidebar(selection: $pane, controller: controller)
                .frame(width: 216)
                .padding(10)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PaneHeader(pane: pane)
                        .padding(.bottom, 6)
                    paneContent
                }
                .padding(.horizontal, 28)
                .padding(.top, 52) // below the title bar, level with the sidebar's header
                .padding(.bottom, 28)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .id(pane) // each part starts at the top
        }
        .foregroundStyle(Theme.ink)
        .background(WindowBackdrop())
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 760, minHeight: 560)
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
        .onChange(of: controller.translatorStatus) {
            if controller.translatorStatus == .ready { controller.refreshUnusedModels() }
        }
        .onChange(of: controller.translator) {
            controller.refreshUnusedModels()
        }
    }

    @ViewBuilder
    private var paneContent: some View {
        switch pane {
        case .dictation:  dictationPane
        case .commands:   commandsPane
        case .cleanup:    cleanupPane
        case .voiceEdit:  voiceEditPane
        case .translate:  translatePane
        case .speech:     speechPane
        case .dictionary: DictionarySettingsView(dictionary: controller.dictionary)
        case .stats:      StatsSettingsView(store: controller.stats)
        case .general:    generalPane
        }
    }

    // MARK: Dictation

    private var dictationPane: some View {
        Group {
            SettingsCard {
                microphoneRow
                CardDivider()
                SettingRow("Push-to-talk key",
                           caption: controller.pushToTalkKey == .fn ? Self.fnNote : "Hold it to dictate. Esc while holding cancels; any other key (a shortcut such as Option+arrow) cancels quietly.") {
                    Picker("Push-to-talk key", selection: keyBinding) {
                        ForEach(PushToTalkKey.all, id: \.id) { key in
                            Text(key.name).tag(key.id)
                        }
                    }
                    .compactMenuPicker()
                    .disabled(controller.state == .recording)
                }
                CardDivider()
                ToggleRow("Double-tap for hands-free",
                          caption: "Double-tap the key to keep listening without holding it. Press it again to stop.",
                          isOn: $handsFree)
            }

            SectionLabel("Sounds")
            SettingsCard {
                ToggleRow("Play sounds", isOn: $playSounds)
                if playSounds {
                    CardDivider()
                    SettingRow("Start sound", caption: "Plays when you press the key.") {
                        Picker("Start sound", selection: $startSound) {
                            ForEach(StartSound.allCases) { sound in
                                Text(sound.title).tag(sound.id)
                            }
                        }
                        .compactMenuPicker()
                        // Play the new choice, so you hear it while picking.
                        .onChange(of: startSound) {
                            DictationSound.start(StartSound.with(id: startSound) ?? .default).play()
                        }
                    }
                    CardDivider()
                    SettingRow("Stop sound", caption: "Plays when the recording ends.") {
                        Picker("Stop sound", selection: $stopSound) {
                            ForEach(StopSound.allCases) { sound in
                                Text(sound.title).tag(sound.id)
                            }
                        }
                        .compactMenuPicker()
                        .onChange(of: stopSound) {
                            DictationSound.stop(StopSound.with(id: stopSound) ?? .default).play()
                        }
                    }
                }
            }
            if playSounds {
                Footnote("You hear each sound as you pick it.")
            }
        }
    }

    private static let fnNote = "Also set System Settings > Keyboard > \"Press 🌐 key to\" > Do Nothing, or Fn opens the emoji picker too."

    // MARK: Voice commands

    /// The rules are in VoiceCommands.swift.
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

    private var commandsPane: some View {
        Group {
            SettingsCard {
                ToggleRow("Voice commands",
                          caption: "Say \"new line\", \"comma\", \"scratch that\" or \"press enter\". Turn off if you need to type those words.",
                          isOn: $voiceCommands)
            }
            if voiceCommands {
                SectionLabel("What you can say")
                SettingsCard {
                    ForEach(Array(Self.voiceCommandList.enumerated()), id: \.element.say) { index, command in
                        if index > 0 { CardDivider() }
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text("“\(command.say)”")
                                .font(.system(size: 12.5, weight: .medium))
                            Spacer(minLength: 8)
                            Text(command.result)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.secondaryText)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                    }
                }
            }
        }
    }

    // MARK: AI cleanup

    private var cleanupPane: some View {
        Group {
            SettingsCard {
                ToggleRow("Clean up with AI",
                          caption: "Removes filler words and false starts and fixes punctuation. It never answers what you say.",
                          isOn: aiCleanupBinding)

                // Voice edit (and translate mode, if set to) uses the same model, so the
                // picker stays while any of them is on.
                if controller.wantsAIModel {
                    CardDivider()
                    SettingRow("Model", caption: aiCleanup ? nil : "Used by voice edit or translation.") {
                        Picker("Model", selection: cleanupModelBinding) {
                            ForEach(CleanupModel.all) { model in
                                Text(model.title).tag(model.id)
                            }
                        }
                        .compactMenuPicker()
                    }
                    cleanupStatusView
                        .padding(.horizontal, 14)
                        .padding(.bottom, controller.cleanupStatus == .off ? 0 : 11)
                }

                if aiCleanup {
                    CardDivider()
                    ToggleRow("Match the app's style",
                              caption: "Casual in Messages and Slack, polite in Mail, exact code names in Xcode and Terminal.",
                              isOn: $appStyles)
                }
            }
            PrivacyNote(text: "The model runs on your Mac. Nothing you say leaves it.")
        }
    }

    // MARK: Voice edit

    private static let editExamples = ["make it shorter", "more formal", "turn this into bullet points", "translate to Spanish"]

    private var voiceEditPane: some View {
        Group {
            SettingsCard {
                ToggleRow("Edit selected text by voice",
                          caption: "Select text in any app, hold the edit key and say what to change. The AI model from AI cleanup rewrites it in place.",
                          isOn: voiceEditBinding)

                if controller.voiceEditEnabled {
                    CardDivider()
                    SettingRow("Edit key",
                               caption: controller.voiceEditKey == .fn
                                   ? "Picking the push-to-talk key swaps the two. " + Self.fnNote
                                   : "Picking the push-to-talk key swaps the two.") {
                        Picker("Edit key", selection: editKeyBinding) {
                            ForEach(PushToTalkKey.all, id: \.id) { key in
                                Text(key.name).tag(key.id)
                            }
                        }
                        .compactMenuPicker()
                        .disabled(controller.state == .recording)
                    }
                }
            }
            if controller.voiceEditEnabled {
                Footnote("Double-tap for hands-free and Esc to cancel work here too. Undo with Cmd+Z.")

                SectionLabel("Try saying")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(Self.editExamples, id: \.self) { example in
                        Text("“\(example)”")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .insetCard(cornerRadius: 10)
                    }
                }
            }
        }
    }

    // MARK: Translate

    private var translatePane: some View {
        Group {
            SettingsCard {
                ToggleRow("Speak one language, type another",
                          caption: "Hold the translate key and speak. Verbly types what you said in the language you pick. Your push-to-talk key works exactly as before.",
                          isOn: translateBinding)

                if controller.translateEnabled {
                    CardDivider()
                    SettingRow("Translate key",
                               caption: controller.translateKey == .fn
                                   ? "Picking a key another feature uses swaps the two. " + Self.fnNote
                                   : "Picking a key another feature uses swaps the two.") {
                        Picker("Translate key", selection: translateKeyBinding) {
                            ForEach(PushToTalkKey.all, id: \.id) { key in
                                Text(key.name).tag(key.id)
                            }
                        }
                        .compactMenuPicker()
                        .disabled(controller.state == .recording)
                    }
                    CardDivider()
                    SettingRow("Type in",
                               caption: Translation.translates(target: controller.translateTarget)
                                   ? nil
                                   : "No translation: types what you said in the language you said it.") {
                        Picker("Type in", selection: translateTargetBinding) {
                            Text("Same language").tag(Translation.sameLanguage)
                            Divider()
                            ForEach(Translation.languages) { language in
                                Text(language.name).tag(language.code)
                            }
                        }
                        .compactMenuPicker()
                    }
                    CardDivider()
                    SettingRow("I speak",
                               caption: "Auto-detect works for most sentences. Pick your language if short phrases come out wrong, or if it mixes up similar languages such as Slovene and Croatian.") {
                        Picker("I speak", selection: translateSpokenBinding) {
                            Text("Auto-detect").tag(Translation.autoDetect)
                            Divider()
                            ForEach(Translation.languages) { language in
                                Text(language.name).tag(language.code)
                            }
                        }
                        .compactMenuPicker()
                    }
                }
            }

            if controller.translateEnabled {
                translateModels
            }
        }
    }

    /// What translate mode needs: a speech model for other languages, and its translation model.
    @ViewBuilder
    private var translateModels: some View {
        if !Translation.canHear(spoken: controller.translateSpoken, model: controller.model) {
            SettingsCard {
                SettingRow("Needs a speech model for other languages",
                           caption: "\(controller.model.title) understands English only. Large v3 understands about 100 languages. Dictation keeps working the same with it.") {
                    Button("Use Large v3") { controller.setModel(.large) }
                        .buttonStyle(.soft)
                        .disabled(!controller.canChangeModel)
                }
                if controller.state == .loadingModel {
                    loadProgress
                        .padding(.horizontal, 14)
                        .padding(.bottom, 11)
                }
            }
        }

        if Translation.translates(target: controller.translateTarget) {
            SectionLabel("Translation model")
            SettingsCard {
                SettingRow("Model",
                           caption: controller.translator == .translateGemma
                               ? "Made for translation and much more accurate. About 2.2 GB, downloaded once, loaded only while this is on."
                               : "Uses the model from AI cleanup (\(controller.cleanupModel.title)). No extra download, but small general models translate less accurately.") {
                    Picker("Model", selection: translatorBinding) {
                        ForEach(Translator.allCases) { translator in
                            Text(translator.title).tag(translator.id)
                        }
                    }
                    .compactMenuPicker()
                }
                Group {
                    if controller.translator == .translateGemma {
                        modelStatusView(controller.translatorStatus,
                                        model: .translateGemma,
                                        retry: { controller.loadTranslatorModel() })
                    } else {
                        cleanupStatusView
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, controller.activeTranslatorStatus == .off ? 0 : 11)
            }
        }

        if controller.translatesWith == .translateGemma, DictationController.parksTranslator {
            Footnote("This Mac has less than 12 GB of memory, so TranslateGemma leaves memory 2 minutes after your last translation and loads again while you speak. The first translation after a break takes a few seconds longer.")
        }
        Footnote("Double-tap for hands-free and Esc to cancel work here too. Voice commands and AI cleanup are made for English dictation, so they are skipped; the dictionary still applies.")
        PrivacyNote(text: "Speech and translation both run on your Mac. Nothing you say leaves it.")
    }

    // MARK: Speech model

    private var speechPane: some View {
        Group {
            SettingsCard {
                SettingRow("Model", caption: controller.state == .loadingModel ? nil : controller.model.detail) {
                    Picker("Model", selection: modelBinding) {
                        ForEach(WhisperModel.all) { model in
                            Text(model.title).tag(model.id)
                        }
                    }
                    .compactMenuPicker()
                    .disabled(!controller.canChangeModel)
                }
                if controller.state == .loadingModel {
                    loadProgress
                        .padding(.horizontal, 14)
                        .padding(.bottom, 11)
                }
                CardDivider()
                ToggleRow("Streaming transcription",
                          caption: "Shows the words in the pill while you speak, and pastes almost right away when you let go. Voice commands, AI cleanup and the dictionary still run at the end. Uses more battery while you dictate, most with the large models.",
                          isOn: $streaming)
                    .disabled(controller.state == .recording)
            }
            if let error = controller.lastError {
                ErrorNote(text: error)
            }
        }
    }

    // MARK: General

    private var generalPane: some View {
        Group {
            SettingsCard {
                ToggleRow("Launch Verbly at login", isOn: loginBinding)
                if loginItemStatus == .requiresApproval {
                    CardDivider()
                    SettingRow("Waiting for approval",
                               caption: "Approve Verbly in System Settings > General > Login Items.") {
                        Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                            .buttonStyle(.soft)
                    }
                }
            }
            if let loginItemError {
                ErrorNote(text: loginItemError)
            }

            SectionLabel("Storage")
            storageCard

            SectionLabel("Updates")
            updatesCard
            if updater.unavailableReason == nil {
                Footnote("Updates come from Verbly's GitHub releases and are checked against Verbly's signature before they install. Your settings, dictionary and models stay.")
            }
        }
    }

    private var updatesCard: some View {
        SettingsCard {
            SettingRow("Version") {
                Text(updater.currentVersion)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
            }
            if let reason = updater.unavailableReason {
                CardDivider()
                CardText(reason)
            } else {
                CardDivider()
                ToggleRow("Check for updates automatically", isOn: $updater.automaticallyChecks)
                CardDivider()
                ToggleRow("Download and install updates automatically", isOn: $updater.automaticallyDownloads)
                    .disabled(!updater.automaticallyChecks)
                CardDivider()
                SettingRow(updater.updateWaiting ? "An update is ready" : "Check now",
                           caption: updater.lastCheck.map { "Last checked \($0.formatted(.relative(presentation: .named)))" }) {
                    Button(updater.updateWaiting ? "Install Update" : "Check Now") { updater.checkForUpdates() }
                        .buttonStyle(SoftButtonStyle(prominent: updater.updateWaiting))
                        .disabled(!updater.canCheckForUpdates)
                }
            }
        }
    }

    // MARK: Storage

    @State private var confirmDelete = false

    /// Models downloaded before and not picked any more, with a button to delete them.
    private var storageCard: some View {
        SettingsCard {
            if let unused = controller.unusedModels {
                if unused.isEmpty {
                    SettingRow("No unused models",
                               caption: "Verbly keeps only the speech and AI cleanup models you picked.") {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.ready)
                    }
                } else {
                    ForEach(unused) { model in
                        SettingRow(model.title) {
                            Text(model.size)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(Theme.secondaryText)
                        }
                        CardDivider()
                    }
                    SettingRow("Unused models",
                               caption: controller.canDeleteModels
                                   ? "Models you tried and no longer use. The ones you picked are kept."
                                   : "Wait until the model has finished loading.") {
                        Button("Delete \(ModelStorage.format(unusedBytes))") {
                            confirmDelete = true
                        }
                        .buttonStyle(.softDestructive)
                        .disabled(!controller.canDeleteModels)
                    }
                    .confirmationDialog("Delete \(unused.count == 1 ? "1 unused model" : "\(unused.count) unused models")?",
                                        isPresented: $confirmDelete) {
                        Button("Delete (\(ModelStorage.format(unusedBytes)))", role: .destructive) {
                            controller.deleteUnusedModels()
                        }
                    } message: {
                        Text("The models you picked stay. If you pick a deleted model again later, Verbly downloads it again.")
                    }
                }
            } else {
                BusyRow("Looking for unused models…")
            }

            if controller.isDeletingModels {
                CardDivider()
                BusyRow("Deleting…")
            } else if let message = controller.storageMessage {
                CardDivider()
                CardText(message)
            }
        }
    }

    private var unusedBytes: Int64 {
        controller.unusedModels?.reduce(0) { $0 + $1.bytes } ?? 0
    }

    // MARK: Microphone

    /// "" stands for the macOS default input, so the picker needs no optional tag.
    private var microphoneRow: some View {
        let chosen = controller.microphoneUID
        let chosenIsConnected = chosen == nil || microphones.all.contains { $0.uid == chosen }
        return SettingRow("Microphone",
                          caption: chosenIsConnected ? nil : "That mic is not connected, so Verbly uses the macOS default input until it is back.") {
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
            .compactMenuPicker()
            .disabled(controller.state == .recording)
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
            ProgressBar(title: "Downloading \(controller.model.title)", fraction: fraction)
        case .preparing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Preparing the model for the Neural Engine. The first time can take a few minutes.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
        }
    }

    private var cleanupStatusView: some View {
        modelStatusView(controller.cleanupStatus, model: controller.cleanupModel,
                        retry: { controller.loadCleanupModel() })
    }

    /// Download progress, loading, ready or failed, for an AI model.
    @ViewBuilder
    private func modelStatusView(_ status: CleanupStatus, model: CleanupModel,
                                 retry: @escaping () -> Void) -> some View {
        switch status {
        case .off:
            EmptyView()
        case .downloading(let fraction):
            ProgressBar(title: "Downloading \(model.title)", fraction: fraction)
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(model.isTranslator
                     ? "Loading the model. Dictation works meanwhile."
                     : "Loading the model. Dictation works meanwhile, without AI cleanup or voice edit.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
        case .ready:
            Label(model.detail, systemImage: "checkmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .failed(let message):
            HStack {
                Text("Could not load the model: \(message)")
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try Again", action: retry)
                    .buttonStyle(.soft)
            }
            .font(.system(size: 11))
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

    private var translateBinding: Binding<Bool> {
        Binding(
            get: { controller.translateEnabled },
            set: { controller.setTranslate($0) }
        )
    }

    private var translateKeyBinding: Binding<String> {
        Binding(
            get: { controller.translateKey.id },
            set: { id in
                if let key = PushToTalkKey.with(id: id) { controller.setKey(key, for: .translate) }
            }
        )
    }

    private var translateTargetBinding: Binding<String> {
        Binding(
            get: { controller.translateTarget },
            set: { controller.setTranslateTarget($0) }
        )
    }

    private var translateSpokenBinding: Binding<String> {
        Binding(
            get: { controller.translateSpoken },
            set: { controller.setTranslateSpoken($0) }
        )
    }

    private var translatorBinding: Binding<String> {
        Binding(
            get: { controller.translator.id },
            set: { id in
                if let translator = Translator.with(id: id) { controller.setTranslator(translator) }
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
        Group {
            SettingsCard {
                ToggleRow("Teach Whisper these words",
                          caption: "Whisper hears the \"Verbly types\" words as a hint before each dictation, so it spells them right more often.",
                          isOn: $dictionaryHints)
            }

            HStack(alignment: .firstTextBaseline) {
                SectionLabel("Your words")
                Spacer()
                Button {
                    dictionary.addEntry()
                } label: {
                    Label("Add Word", systemImage: "plus")
                }
                .buttonStyle(.softProminent)
            }

            SettingsCard {
                if dictionary.entries.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "character.book.closed")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(Theme.tertiaryText)
                        Text("No words yet. Click Add Word, then type what Whisper writes and what you want instead, for example \"cooper netties\" → \"Kubernetes\".")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 8) {
                        Text("WHISPER WRITES").frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(width: 14, height: 1)
                        Text("VERBLY TYPES").frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear.frame(width: 18, height: 1)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 2)

                    ForEach($dictionary.entries) { $entry in
                        HStack(spacing: 8) {
                            TextField("Whisper writes", text: $entry.heard, prompt: Text("(optional)"))
                                .glassField()
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.tertiaryText)
                                .frame(width: 14)
                            TextField("Verbly types", text: $entry.replacement, prompt: Text("SwiftUI"))
                                .glassField()
                            Button {
                                dictionary.removeEntry(entry.id)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.secondaryText)
                            }
                            .buttonStyle(.plain)
                            .frame(width: 18)
                            .help("Remove this word")
                        }
                        .labelsHidden()
                        .font(.system(size: 12.5))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                    }
                    Color.clear.frame(height: 6)
                }
            }

            Footnote("For names, brands and code terms. Matches whole words in any letter case. Leave the right side empty to delete a word, or the left side empty to only teach Whisper the spelling.")
        }
    }
}

// MARK: Sidebar

private struct SettingsSidebar: View {
    @Binding var selection: SettingsPane
    @ObservedObject var controller: DictationController
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Verbly")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Version \(updater.currentVersion)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)

            ForEach(SettingsPane.allCases) { pane in
                SidebarButton(pane: pane, selected: selection == pane) {
                    selection = pane
                }
            }

            Spacer(minLength: 12)

            StatusLine(summary: controller.statusSummary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .insetCard(cornerRadius: 10)
        }
        .padding(.top, 42) // the window buttons sit above, in the corner
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .frame(maxHeight: .infinity, alignment: .top)
        .darkGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: 0.3, shadow: true)
    }
}

private struct SidebarButton: View {
    let pane: SettingsPane
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: pane.symbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(selected ? Theme.base : Theme.ink)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? Theme.ink : Color.white.opacity(0.08)))
                Text(pane.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(selected ? 0.12 : hovering ? 0.05 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

// MARK: Building blocks (StatsView uses some of them too)

private struct PaneHeader: View {
    let pane: SettingsPane

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: pane.symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 40, height: 40)
                .darkGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous), tint: 0.2)
            VStack(alignment: .leading, spacing: 3) {
                Text(pane.title)
                    .font(.system(size: 22, weight: .bold))
                Text(pane.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

/// Rows on one soft card.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .insetCard()
    }
}

/// A title, an optional caption under it, and a control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    let caption: String?
    @ViewBuilder var control: Control

    init(_ title: String, caption: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.caption = caption
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let caption {
                    Text(caption)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

/// A row with a switch on the right.
struct ToggleRow: View {
    let title: String
    let caption: String?
    @Binding var isOn: Bool

    init(_ title: String, caption: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.caption = caption
        _isOn = isOn
    }

    var body: some View {
        SettingRow(title, caption: caption) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

struct CardDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 0.5)
            .padding(.leading, 14)
    }
}

/// Plain secondary text inside a card.
private struct CardText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A spinner and a few words inside a card.
private struct BusyRow: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text)
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.secondaryText)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

/// Small capitals above a card.
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(Theme.tertiaryText)
            .padding(.leading, 4)
            .padding(.top, 10)
    }
}

/// Small grey text under a card.
struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.tertiaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

struct PrivacyNote: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "lock.shield")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 4)
    }
}

/// "Downloading Large v3   42%" over a thin bar.
private struct ProgressBar: View {
    let title: String
    let fraction: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(fraction * 100))%").monospacedDigit()
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
                .tint(Theme.ink)
        }
    }
}
