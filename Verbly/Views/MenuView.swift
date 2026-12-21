import AppKit
import SwiftUI

/// The menu that opens from the menu bar icon.
struct MenuView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var updater = AppUpdater.shared

    var body: some View {
        switch controller.state {
        case .needsPermissions:
            Text("Verbly needs permissions")
            Button("Open Microphone settings")        { Permissions.openSettings(.microphone) }
            Button("Open Input Monitoring settings")  { Permissions.openSettings(.inputMonitoring) }
            Button("Open Accessibility settings")     { Permissions.openSettings(.accessibility) }
            Text("After granting Input Monitoring, restart Verbly.")
            Button("Try again")                       { controller.start() }
            Button("Restart Verbly")                  { Permissions.relaunch() }
            Divider()
            Text("Switched on but Verbly still asks? (common after an update)")
            Button("Reset Verbly's permissions and restart") { Permissions.resetAndRelaunch() }
        case .loadingModel:
            switch controller.loadPhase {
            case .downloading(let fraction):
                Text("Downloading \(controller.model.title)... \(Int(fraction * 100))%")
            case .preparing:
                Text("Preparing \(controller.model.title)... (first time can take a few minutes)")
            }
        case .error(let message):
            Text(message)
            Button("Try again") { controller.start() }
        case .recording where controller.isEditing:
            if controller.recordingMode == .locked {
                Text("Listening for an edit hands-free... press \(controller.voiceEditKey.name) to stop, Esc to cancel")
            } else {
                Text("Listening for an edit... release \(controller.voiceEditKey.name) to stop, Esc to cancel")
            }
        case .recording:
            if controller.recordingMode == .locked {
                Text("Listening hands-free... press \(controller.pushToTalkKey.name) to stop, Esc to cancel")
            } else {
                Text("Listening... release \(controller.pushToTalkKey.name) to stop, Esc to cancel")
            }
        case .transcribing:
            if controller.isEditing {
                Text(controller.isPolishing ? "Editing..." : "Transcribing...")
            } else {
                Text(controller.isPolishing ? "Polishing..." : "Transcribing...")
            }
        case .idle:
            Text("Hold \(controller.pushToTalkKey.name) to dictate, double-tap for hands-free")
            if controller.voiceEditEnabled {
                Text("Select text and hold \(controller.voiceEditKey.name) to edit it by voice")
            }
        }

        if let lastError = controller.lastError {
            Text(lastError)
        }

        if !controller.history.items.isEmpty {
            Menu("Recent Dictations") {
                Text("Click one to copy it, then paste with Cmd+V")
                ForEach(controller.history.items) { dictation in
                    Button(dictation.menuTitle) { controller.copyToClipboard(dictation) }
                }
                Divider()
                Button("Clear History") { controller.clearHistory() }
            }
        }

        Divider()
        if updater.unavailableReason == nil {
            Button(updater.updateWaiting ? "Update Available..." : "Check for Updates...") {
                updater.checkForUpdates()
            }
            .disabled(!updater.canCheckForUpdates)
        }
        Button("Settings...") { controller.openSettings() }
            .keyboardShortcut(",")
        Button("Quit Verbly") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
