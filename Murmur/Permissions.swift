import AppKit
import ApplicationServices
import AVFoundation
import CoreGraphics

/// The three permissions Murmur needs.
///
/// | Permission       | Why                    | Where the user grants it                                |
/// |------------------|------------------------|---------------------------------------------------------|
/// | Microphone       | Record your voice      | Prompt on first use                                     |
/// | Input Monitoring | See the global hotkey  | System Settings > Privacy & Security > Input Monitoring |
/// | Accessibility    | Send the Cmd+V paste   | System Settings > Privacy & Security > Accessibility    |
enum Permissions {
    // MARK: Microphone

    static var microphone: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Shows the system prompt the first time. Returns false right away if the
    /// user denied it before (then only System Settings can change it).
    static func requestMic() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    // MARK: Accessibility (needed to post the paste keystroke)

    static var accessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    // MARK: Input Monitoring (needed to see the hotkey)

    static var inputMonitoring: Bool { CGPreflightListenEventAccess() }

    static func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
    }

    // MARK: Settings deep links

    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case inputMonitoring = "Privacy_ListenEvent"
        case microphone = "Privacy_Microphone"
    }

    /// Opens System Settings on the right Privacy & Security page.
    static func openSettings(_ pane: Pane) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)") else { return }
        NSWorkspace.shared.open(url)
    }
}
