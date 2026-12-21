import AppKit
import SwiftUI

/// Whether the pill is on screen, so SwiftUI can animate it in and out.
@MainActor
final class PillPresence: ObservableObject {
    @Published var visible = false
}

/// A small floating window that never takes focus, so the paste still goes to the
/// app you were typing in.
@MainActor
final class PillWindow {
    private var panel: NSPanel?
    private let presence = PillPresence()
    private var hideWork: DispatchWorkItem?

    /// The panel is a little bigger than the pill, so its shadow and the spring
    /// animation are not cut off at the edges. Wide enough for the live text of
    /// streaming transcription (see LiveTextView); the rest of the panel is clear.
    private static let size = NSSize(width: 480, height: 72)

    func show(controller: DictationController) {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.isFloatingPanel = true
            p.level = .statusBar
            p.isOpaque = false            // without this the clear background draws as a grey box
            p.backgroundColor = .clear
            p.hasShadow = false           // SwiftUI draws a soft shadow that follows the capsule
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false   // panels hide when their app is inactive, and Verbly is never active
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.contentView = NSHostingView(rootView: PillView(controller: controller,
                                                             levels: controller.levels,
                                                             live: controller.liveText,
                                                             presence: presence))
            panel = p
        }

        hideWork?.cancel()
        hideWork = nil
        if presence.visible == false || panel?.isVisible == false {
            position()
        }
        panel?.orderFrontRegardless()
        // Next run loop turn, so the pill animates in instead of popping up.
        DispatchQueue.main.async { self.presence.visible = true }
    }

    /// Animates the pill out, then removes the window.
    func hide() {
        presence.visible = false
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.presence.visible else { return }
            self.panel?.orderOut(nil)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// Bottom centre of the screen the mouse is on (where you are working).
    private func position() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        else { return }
        let f = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2,
                                     y: f.minY + 64))
    }
}
