import ServiceManagement
import SwiftUI

/// Settings: push-to-talk key, Whisper model, launch at login.
struct SettingsView: View {
    @ObservedObject var controller: DictationController

    /// Read from macOS (SMAppService), which is the real source of truth.
    @State private var launchAtLogin = false
    @State private var loginItemStatus: SMAppService.Status = .notRegistered
    @State private var loginItemError: String?

    var body: some View {
        Form {
            Section("Dictation") {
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
            }

            Section("Speech model") {
                Picker("Model", selection: modelBinding) {
                    ForEach(WhisperModel.all) { model in
                        Text(model.title).tag(model.id)
                    }
                }
                .disabled(!controller.canChangeModel)

                if controller.state == .loadingModel {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Downloading and preparing the model. The first time can take a few minutes.")
                    }
                    .font(.caption)
                } else {
                    Text(controller.model.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let error = controller.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("General") {
                Toggle("Launch Murmur at login", isOn: loginBinding)

                if loginItemStatus == .requiresApproval {
                    HStack {
                        Text("Approve Murmur in System Settings > General > Login Items.")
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
        .frame(width: 460, height: 420)
        .onAppear(perform: refreshLoginItem)
    }

    // MARK: Bindings that go through the controller, so changes are saved and applied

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
