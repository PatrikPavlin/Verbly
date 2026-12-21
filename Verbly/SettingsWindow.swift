import AppKit
import SwiftUI

/// The Settings window.
///
/// A plain NSWindow instead of SwiftUI's `Settings` scene: in a menu bar app with no Dock
/// icon, the `Settings` scene often opens behind other apps or not at all.
@MainActor
final class SettingsWindow {
    private var window: NSWindow?

    func show(controller: DictationController) {
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(controller: controller))
            let w = NSWindow(contentViewController: hosting)
            w.title = "Verbly Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false // closing only hides it, so it can be shown again
            w.center()
            window = w
        }
        // Verbly is never the active app, so bring it forward or the window opens behind others.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
