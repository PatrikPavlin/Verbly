import SwiftUI

/// What Verbly is doing right now in a few words, with a colour, for the menu and Settings.
struct StatusSummary: Equatable {
    let title: String
    let color: Color
    var pulsing = false
}

extension DictationController {
    var statusSummary: StatusSummary {
        switch state {
        case .needsPermissions:
            return StatusSummary(title: "Needs permissions", color: Theme.warning)
        case .loadingModel:
            switch loadPhase {
            case .downloading(let fraction):
                return StatusSummary(title: "Downloading model, \(Int(fraction * 100))%", color: Theme.busy)
            case .preparing:
                return StatusSummary(title: "Preparing model", color: Theme.busy)
            }
        case .error:
            return StatusSummary(title: "Something went wrong", color: Theme.danger)
        case .recording:
            let what = isEditing ? "Listening for an edit" : isTranslating ? "Listening to translate" : "Listening"
            return StatusSummary(title: recordingMode == .locked ? "\(what), hands-free" : what,
                                 color: Theme.listening, pulsing: true)
        case .transcribing:
            if isPolishing {
                let title = isEditing ? "Editing" : isTranslating ? "Translating" : "Polishing"
                return StatusSummary(title: title, color: Theme.busy, pulsing: true)
            }
            return StatusSummary(title: "Transcribing", color: Theme.busy, pulsing: true)
        case .idle:
            return StatusSummary(title: "Ready", color: Theme.ready)
        }
    }
}

/// A dot and the status words on one line.
struct StatusLine: View {
    let summary: StatusSummary

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(color: summary.color, pulsing: summary.pulsing)
            Text(summary.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
    }
}
