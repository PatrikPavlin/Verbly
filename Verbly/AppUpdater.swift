import AppKit
import Sparkle

/// Auto updates with Sparkle (https://sparkle-project.org).
///
/// Once a day Verbly reads `SUFeedURL` from Info.plist: appcast.xml on the newest GitHub
/// release. When it names a newer version, Sparkle shows what is new and offers to install it.
/// Every update .zip is signed with a free EdDSA key (no Apple Developer ID involved), and
/// Sparkle installs it only if the signature matches `SUPublicEDKey`, the public half that is
/// built into the app. See RELEASING.md > Auto updates.
///
/// Off in Debug builds from Xcode, and in builds without an update key.
@MainActor
final class AppUpdater: NSObject, ObservableObject {
    static let shared = AppUpdater()

    /// Why this copy cannot update itself, or nil when it can.
    let unavailableReason: String?
    /// False while a check or an update is already running.
    @Published private(set) var canCheckForUpdates = false
    /// A scheduled check found an update that you have not looked at yet. Shown in the menu.
    @Published private(set) var updateWaiting = false

    private var controller: SPUStandardUpdaterController?
    private var canCheckObservation: NSKeyValueObservation?

    private override init() {
        unavailableReason = Self.setupProblem()
        super.init()
        guard unavailableReason == nil else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: self
        )
        self.controller = controller
        canCheckObservation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.canCheckForUpdates = self.controller?.updater.canCheckForUpdates ?? false
            }
        }
    }

    func checkForUpdates() {
        guard let controller else { return }
        // A menu bar app is never the active app, so the update window would open behind others.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    /// Settings > Updates. Saved by Sparkle in Verbly's preferences.
    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }

    var automaticallyDownloads: Bool {
        get { controller?.updater.automaticallyDownloadsUpdates ?? false }
        set {
            objectWillChange.send()
            controller?.updater.automaticallyDownloadsUpdates = newValue
        }
    }

    var lastCheck: Date? { controller?.updater.lastUpdateCheckDate }

    var currentVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private static func setupProblem() -> String? {
        #if DEBUG
        return "Updates are off in builds from Xcode. Release copies update themselves."
        #else
        let key = (Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        if key.isEmpty {
            return "This copy was built without an update key, so it cannot update itself."
        }
        return nil
        #endif
    }
}

// Sparkle calls these on the main thread.
extension AppUpdater: SPUStandardUserDriverDelegate {
    /// Verbly is a menu bar app, so a scheduled update must not pop up a window behind
    /// other apps. Sparkle then waits for us to show it ("gentle reminders").
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                               forUpdate update: SUAppcastItem,
                                                               state: SPUUserUpdateState) {
        let userInitiated = state.userInitiated
        MainActor.assumeIsolated {
            guard !userInitiated else { return }
            updateWaiting = true
            // Bring the update window to the front, where it can be seen.
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        MainActor.assumeIsolated { updateWaiting = false }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { updateWaiting = false }
    }
}
