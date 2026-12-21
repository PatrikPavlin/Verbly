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
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in DictationController.shared.start() }
    }
}
