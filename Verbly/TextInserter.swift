import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Puts text into whatever app is focused, and reads the text selected there.
///
/// The method that works in almost every app: put the text on the clipboard,
/// simulate Cmd+V, then restore the user's old clipboard.
/// Needs the Accessibility permission. Does not work in password fields (macOS blocks it).
@MainActor
enum TextInserter {
    static func insert(_ text: String) {
        let pb = NSPasteboard.general

        // 1. Save everything currently on the clipboard.
        let saved = snapshot(of: pb)

        // 2. Put our text on it. The "transient" marker tells clipboard managers to ignore it.
        pb.clearContents()
        pb.setString(text, forType: .string)
        pb.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        let ourChangeCount = pb.changeCount

        // 3. Press Cmd+V.
        pressCommandV()

        // 4. Restore the old clipboard after the paste has been handled,
        //    unless the user copied something new in the meantime.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard pb.changeCount == ourChangeCount else { return }
            restore(saved, to: pb)
        }
    }

    /// Puts text on the clipboard for the user to paste (when the app changed during a voice edit).
    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Presses Return, for the "press enter" voice command (sends a chat message).
    /// After a paste it waits a moment, so apps that paste asynchronously (Slack, web apps)
    /// have the text in the box before Return sends it.
    static func pressReturn(afterPaste: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (afterPaste ? 0.15 : 0)) {
            pressKey(kVK_Return, flags: [])
        }
    }

    // MARK: Selected text (voice edit)

    /// The text selected in the focused app, or nil if nothing is selected.
    ///
    /// First asks the app through Accessibility, which most native apps (Notes, Mail, Pages,
    /// TextEdit, Xcode) answer without touching the clipboard. For apps that do not answer
    /// (many browsers and Electron apps), Verbly presses Cmd+C, reads the copy, and puts
    /// the old clipboard back.
    static func selectedText() async -> String? {
        if let text = accessibilitySelection() { return text }
        return await copySelection()
    }

    private static func accessibilitySelection() -> String? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement // checked just above

        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success,
              let text = selected as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    /// Presses Cmd+C and reads what the app copied. With nothing selected, most apps copy
    /// nothing, so the clipboard does not change and the answer is nil.
    private static func copySelection() async -> String? {
        let pb = NSPasteboard.general
        let saved = snapshot(of: pb)
        let before = pb.changeCount

        pressKey(kVK_ANSI_C, flags: .maskCommand)

        // Apps copy within a few milliseconds; browsers can take a little longer.
        var waited = 0
        while pb.changeCount == before, waited < 12 {
            try? await Task.sleep(for: .milliseconds(25))
            waited += 1
        }
        guard pb.changeCount != before else { return nil }

        // Files copied in Finder also have a text form (their names), which is not a selection.
        let isFiles = pb.types?.contains(.fileURL) ?? false
        let text = isFiles ? nil : pb.string(forType: .string)
        restore(saved, to: pb)

        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    // MARK: Clipboard

    private typealias Snapshot = [[NSPasteboard.PasteboardType: Data]]

    private static func snapshot(of pb: NSPasteboard) -> Snapshot {
        (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { dict[type] = data }
            }
            return dict
        }
    }

    private static func restore(_ snapshot: Snapshot, to pb: NSPasteboard) {
        pb.clearContents()
        let items: [NSPasteboardItem] = snapshot.map { dict in
            let item = NSPasteboardItem()
            for (type, data) in dict { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { pb.writeObjects(items) }
    }

    // MARK: Keys

    private static func pressCommandV() {
        // Exactly Cmd, so a held Option does not turn it into Cmd+Option+V.
        pressKey(kVK_ANSI_V, flags: .maskCommand)
    }

    /// Posts a key press with exactly these modifiers, marked as Verbly's own
    /// so HotkeyMonitor does not take it for a shortcut.
    private nonisolated static func pressKey(_ key: Int, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true)
        let up   = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
        for event in [down, up] {
            event?.flags = flags
            event?.setIntegerValueField(.eventSourceUserData, value: SyntheticEvent.marker)
        }
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
