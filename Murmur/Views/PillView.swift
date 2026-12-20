import SwiftUI

/// The floating pill: a live waveform while recording, a spinner while transcribing.
struct PillView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject var levels: AudioLevels

    var body: some View {
        HStack(spacing: 10) {
            switch controller.state {
            case .recording:
                WaveformView(levels: levels.values)
            case .transcribing:
                ProgressView().controlSize(.small)
                Text("Transcribing").font(.system(size: 13, weight: .medium))
            default:
                EmptyView()
            }
        }
        .padding(.horizontal, 18)
        .frame(width: 200, height: 48)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }
}
