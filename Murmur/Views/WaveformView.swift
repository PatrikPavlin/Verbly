import SwiftUI

/// Vertical bars whose height follows the microphone loudness.
struct WaveformView: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { i in
                Capsule()
                    .fill(.primary)
                    .frame(width: 3, height: max(4, CGFloat(levels[i]) * 30))
                    .animation(.easeOut(duration: 0.08), value: levels[i])
            }
        }
        .frame(height: 32)
    }
}
