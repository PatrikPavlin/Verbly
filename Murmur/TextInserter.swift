import AppKit
import Carbon.HIToolbox

/// Puts text into whatever app is focused.
///
/// The method that works in almost every app: put the text on the clipboard,
/// simulate Cmd+V, then restore the user's old clipboard.
/// Needs the Accessibility permission. Does not work in password fields (macOS blocks it).
@MainActor
enum TextInserter {
    static func insert(_ text: String) {
        let pb = NSPasteboard.general

        // 1. Save everything currently on the clipboard.
        let snapshot: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { dict[type] = data }
            }
            return dict
        }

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
            pb.clearContents()
            let items: [NSPasteboardItem] = snapshot.map { dict in
                let item = NSPasteboardItem()
                for (type, data) in dict { item.setData(data, forType: type) }
                return item
            }
            if !items.isEmpty { pb.writeObjects(items) }
        }
    }

    /// Presses Return, for the "press enter" voice command (sends a chat message).
    /// After a paste it waits a moment, so apps that paste asynchronously (Slack, web apps)
    /// have the text in the box before Return sends it.
    static func pressReturn(afterPaste: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (afterPaste ? 0.15 : 0)) {
            pressKey(kVK_Return, flags: [])
        }
    }

    private static func pressCommandV() {
        // Exactly Cmd, so a held Option does not turn it into Cmd+Option+V.
        pressKey(kVK_ANSI_V, flags: .maskCommand)
    }

    /// Posts a key press with exactly these modifiers.
    private nonisolated static func pressKey(_ key: Int, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true)
        let up   = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
        down?.flags = flags
        up?.flags   = flags
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
