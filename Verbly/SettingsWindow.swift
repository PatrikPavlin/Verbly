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
            hosting.sizingOptions = [.minSize] // the window can grow; SwiftUI sets the smallest size
            let w = NSWindow(contentViewController: hosting)
            w.title = "Verbly Settings"
            // The content runs under a see-through title bar, so the glass sidebar reaches the
            // top and the close buttons sit on it, like System Settings on macOS 26.
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.appearance = Theme.darkAppearance
            w.backgroundColor = NSColor(Theme.base)
            w.setContentSize(NSSize(width: 820, height: 640))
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
