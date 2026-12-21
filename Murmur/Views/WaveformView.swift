import SwiftUI

/// Bars whose height follows the microphone loudness. The newest values sit in the
/// middle and spread out to both sides, so the wave grows from the centre.
struct WaveformView: View {
    let levels: [Float]

    /// How many of the newest values to show on each side of the middle.
    private static let half = 9

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<(Self.half * 2), id: \.self) { i in
                Capsule()
                    .fill(.white)
                    .frame(width: 3, height: height(at: i))
                    .animation(.easeOut(duration: 0.1), value: height(at: i))
            }
        }
        .frame(height: 24)
    }

    /// Bar i shows the value that is `distance` steps old, where `distance` is how far
    /// the bar is from the middle. Outer bars are also a little shorter, like a lens.
    private func height(at i: Int) -> CGFloat {
        let distance = i < Self.half ? Self.half - 1 - i : i - Self.half
        let index = levels.count - 1 - distance
        let level = index >= 0 ? CGFloat(levels[index]) : 0
        let taper = 1 - CGFloat(distance) / CGFloat(Self.half) * 0.45
        // A square root lifts quiet speech, so the wave moves even when you talk softly.
        return max(3, sqrt(min(1, level)) * 24 * taper)
    }
}
