import AppKit
import SwiftUI

/// The popup that opens from the menu bar icon: a small dark glass panel with what Verbly
/// is doing, how to dictate, the recent dictations and the Settings, Updates and Quit buttons.
/// macOS draws the panel's glass itself (MenuBarExtra in window style).
struct MenuView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject private var updater = AppUpdater.shared
    @AppStorage(SettingsKey.handsFree) private var handsFree = true

    @State private var showAllHistory = false
    @State private var copiedID: UUID?
    @State private var windowRef = WindowRef()

    /// Recent dictations shown before "Show all".
    private static let shortHistory = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            stateCard
            if let lastError = controller.lastError, !stateShowsItsOwnError {
                ErrorNote(text: lastError)
            }
            if !controller.history.items.isEmpty {
                historySection
            }
            footer
        }
        .padding(14)
        .frame(width: 320)
        .foregroundStyle(Theme.ink)
        .background(WindowReader(ref: windowRef))
        .environment(\.colorScheme, .dark)
    }

    /// Closes the popup, as a menu does after a click.
    private func dismiss() {
        windowRef.window?.close()
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Verbly")
                    .font(.system(size: 14, weight: .semibold))
                StatusLine(summary: controller.statusSummary)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: State

    private var stateShowsItsOwnError: Bool {
        if case .error = controller.state { return true }
        return false
    }

    @ViewBuilder
    private var stateCard: some View {
        Group {
            switch controller.state {
            case .needsPermissions:
                PermissionsCard(controller: controller)
            case .loadingModel:
                loadingCard
            case .error(let message):
                VStack(alignment: .leading, spacing: 10) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Try Again") { controller.start() }
                        .buttonStyle(.softProminent)
                }
            case .recording:
                recordingCard
            case .transcribing:
                HStack(spacing: 10) {
                    PulsingDots()
                    Text(controller.statusSummary.title + "...")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: 34)
            case .idle:
                idleCard
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .insetCard()
    }

    private var idleCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HintRow(symbol: "mic.fill", before: "Hold", key: controller.pushToTalkKey.name, after: "to dictate")
            if handsFree {
                HintRow(symbol: "lock.fill", before: "Double-tap", key: controller.pushToTalkKey.name,
                        after: "for hands-free")
            }
            if controller.voiceEditEnabled {
                HintRow(symbol: "pencil", before: "Select text, hold", key: controller.voiceEditKey.name,
                        after: "to edit")
            }
            if controller.translateEnabled {
                HintRow(symbol: "globe", before: "Hold", key: controller.translateKey.name,
                        after: translateHint)
            }
        }
    }

    /// "to type in Spanish", or "to dictate in any language" with "Type in: Same language".
    private var translateHint: String {
        guard let target = Translation.language(code: controller.translateTarget) else {
            return "to dictate in any language"
        }
        return "to type in \(target.name)"
    }

    private var recordingCard: some View {
        let key = controller.activeKey
        let locked = controller.recordingMode == .locked
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                if let symbol = controller.modeSymbol {
                    Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                }
                if locked {
                    Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold))
                }
                LiveWaveform(levels: controller.levels)
            }
            .frame(maxWidth: .infinity)
            HStack(spacing: 4) {
                Text(locked ? "Press" : "Release")
                KeyCap(name: key.name)
                Text("to stop,")
                KeyCap(name: "Esc")
                Text("to cancel")
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryText)
        }
    }

    @ViewBuilder
    private var loadingCard: some View {
        switch controller.loadPhase {
        case .downloading(let fraction):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Downloading \(controller.model.title)")
                    Spacer()
                    Text("\(Int(fraction * 100))%")
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryText)
                }
                .font(.system(size: 12, weight: .medium))
                ProgressView(value: fraction)
                    .progressViewStyle(.linear)
                    .tint(Theme.ink)
            }
        case .preparing:
            HStack(alignment: .top, spacing: 10) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Preparing \(controller.model.title)")
                        .font(.system(size: 12, weight: .medium))
                    Text("The first time can take a few minutes.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
    }

    // MARK: Recent dictations

    private var historySection: some View {
        let items = controller.history.items
        let shown = showAllHistory ? items : Array(items.prefix(Self.shortHistory))
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("RECENT")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
                Button("Clear") { controller.clearHistory() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 4)

            Group {
                if showAllHistory {
                    ScrollView { historyList(shown) }
                        .frame(height: min(CGFloat(shown.count) * 29, 232))
                } else {
                    historyList(shown)
                }
            }
            .padding(4)
            .insetCard()

            HStack {
                Text("Click one to copy it, then paste with Cmd+V")
                Spacer()
                if items.count > Self.shortHistory {
                    Button(showAllHistory ? "Show less" : "Show all \(items.count)") {
                        withAnimation(.easeOut(duration: 0.2)) { showAllHistory.toggle() }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.ink)
                }
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Theme.tertiaryText)
            .padding(.horizontal, 4)
        }
    }

    private func historyList(_ shown: [Dictation]) -> some View {
        VStack(spacing: 1) {
            ForEach(shown) { dictation in
                HistoryRow(dictation: dictation, copied: copiedID == dictation.id) {
                    copy(dictation)
                }
            }
        }
    }

    private func copy(_ dictation: Dictation) {
        controller.copyToClipboard(dictation)
        copiedID = dictation.id
        // Long enough to see the tick, then close like a menu does.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            dismiss()
            copiedID = nil
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            if updater.unavailableReason == nil {
                Button {
                    dismiss()
                    updater.checkForUpdates()
                } label: {
                    FooterLabel(title: updater.updateWaiting ? "Update" : "Updates",
                                symbol: updater.updateWaiting ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                }
                .buttonStyle(SoftButtonStyle(prominent: updater.updateWaiting))
                .disabled(!updater.canCheckForUpdates)
                .help(updater.updateWaiting ? "An update is ready to install" : "Check for updates")
            }
            Button {
                dismiss()
                controller.openSettings()
            } label: {
                FooterLabel(title: "Settings", symbol: "gearshape")
            }
            .buttonStyle(.soft)
            .keyboardShortcut(",")
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                FooterLabel(title: "Quit", symbol: "power")
            }
            .buttonStyle(.soft)
            .keyboardShortcut("q")
        }
    }
}

// MARK: Parts

private struct FooterLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
            Text(title)
        }
        .frame(maxWidth: .infinity)
    }
}

/// "[icon] Hold [Fn] to dictate"
private struct HintRow: View {
    let symbol: String
    let before: String
    let key: String
    let after: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 18)
            Text(before)
            KeyCap(name: key)
            Text(after)
        }
        .font(.system(size: 12))
    }
}

/// One recent dictation. Lights up on hover; shows a tick once copied.
private struct HistoryRow: View {
    let dictation: Dictation
    let copied: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(dictation.timeText)
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.tertiaryText)
                Text(dictation.preview)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(copied ? Theme.ready : Theme.secondaryText)
                    .opacity(copied || hovering ? 1 : 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(hovering ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(dictation.text)
    }
}

/// What to do when a permission is missing. Each row shows a tick once it is granted
/// (checked every second while the popup is open).
private struct PermissionsCard: View {
    @ObservedObject var controller: DictationController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Verbly needs three permissions")
                    .font(.system(size: 13, weight: .semibold))
                Text("Click one to open its page in System Settings.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }

            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(spacing: 4) {
                    row("Microphone", symbol: "mic.fill", granted: Permissions.microphone) {
                        Permissions.openSettings(.microphone)
                    }
                    row("Input Monitoring", symbol: "keyboard", granted: Permissions.inputMonitoring) {
                        Permissions.openSettings(.inputMonitoring)
                    }
                    row("Accessibility", symbol: "accessibility", granted: Permissions.accessibility) {
                        Permissions.openSettings(.accessibility)
                    }
                }
            }

            Text("After granting Input Monitoring, restart Verbly.")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)

            HStack(spacing: 6) {
                Button("Try Again") { controller.start() }
                    .buttonStyle(.softProminent)
                Button("Restart Verbly") { Permissions.relaunch() }
                    .buttonStyle(.soft)
            }

            Rectangle().fill(Theme.hairline).frame(height: 0.5)

            VStack(alignment: .leading, spacing: 6) {
                Text("Switched on but Verbly still asks? (common after an update)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Reset Verbly's permissions and restart") { Permissions.resetAndRelaunch() }
                    .buttonStyle(.softDestructive)
            }
        }
    }

    private func row(_ title: String, symbol: String, granted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 18)
                Text(title)
                Spacer()
                Image(systemName: granted ? "checkmark.circle.fill" : "arrow.up.forward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(granted ? Theme.ready : Theme.secondaryText)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.soft)
    }
}

/// The waveform in the popup while you dictate. Its own view, so only it redraws
/// with every loudness value.
private struct LiveWaveform: View {
    @ObservedObject var levels: AudioLevels

    var body: some View {
        WaveformView(levels: levels.values)
    }
}

/// A red note under the status, for the last error.
struct ErrorNote: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(.system(size: 11))
            .foregroundStyle(Theme.danger)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.danger.opacity(0.10)))
    }
}
