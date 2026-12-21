import SwiftUI

/// App entry: a menu bar app with no Dock icon (LSUIElement = YES in Info.plist).
@main
struct VerblyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var controller = DictationController.shared

    init() {
        // Before DictationController reads any setting (it is created lazily, after this).
        RenameMigration.runOnce()
    }

    var body: some Scene {
        MenuBarExtra("Verbly", systemImage: controller.menuIcon) {
            MenuView(controller: controller)
        }
        // A small glass panel instead of a plain menu, so it can match the rest of Verbly.
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Verbly is always dark, like its icon: Settings, the menu bar popup, alerts and
        // the update windows too, whatever the Mac's own appearance is.
        NSApp.appearance = Theme.darkAppearance
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests run inside the app: no permission prompts, model downloads or updates then.
        guard !Self.isRunningTests else { return }
        Task { @MainActor in
            DictationController.shared.start()
            _ = AppUpdater.shared // starts Sparkle, which then checks for updates on its own schedule
        }
    }

    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}
