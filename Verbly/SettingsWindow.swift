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
            w.titlebarSeparatorStyle = .none
            // An empty toolbar makes the title bar taller, which moves the red, yellow and green
            // buttons down into the sidebar's top corner instead of over its edge.
            w.toolbar = NSToolbar(identifier: "VerblySettings")
            w.toolbarStyle = .unified
            // Not movable by its background: then every click on a SwiftUI button first waits
            // to see if it is a window drag, which made clicks feel slow. Drag by the top instead.
            w.isMovableByWindowBackground = false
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
