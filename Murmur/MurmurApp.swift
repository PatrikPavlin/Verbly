import SwiftUI

/// App entry: a menu bar app with no Dock icon (LSUIElement = YES in Info.plist).
@main
struct MurmurApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var controller = DictationController.shared

    var body: some Scene {
        MenuBarExtra("Murmur", systemImage: controller.menuIcon) {
            MenuView(controller: controller)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in DictationController.shared.start() }
    }
}
