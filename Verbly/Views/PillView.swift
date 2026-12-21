import SwiftUI

/// The floating pill. Small dark glass, like a Dynamic Island at the bottom of the screen:
/// a live waveform while recording (with a lock in hands-free mode), then soft pulsing
/// dots while Verbly transcribes and polishes the text. A pencil marks a voice edit, a
/// globe a translation.
/// With streaming transcription on, the words heard so far run beside the waveform.
struct PillView: View {
    @ObservedObject var controller: DictationController
    @ObservedObject var levels: AudioLevels
    @ObservedObject var live: LiveText
    @ObservedObject var presence: PillPresence

    var body: some View {
        content
            .padding(.horizontal, 14)
            .frame(height: 36)
            // Dark Liquid Glass on macOS 26 (a dark blur before). Tinted well towards black,
            // so the white waveform stays readable over a white page too.
            .darkGlass(in: Capsule(), tint: 0.6, shadow: true)
            .environment(\.colorScheme, .dark) // white content on the dark capsule, in light mode too
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: phase)
            .scaleEffect(presence.visible ? 1 : 0.6, anchor: .bottom)
            .opacity(presence.visible ? 1 : 0)
            .offset(y: presence.visible ? 0 : 10)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: presence.visible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// What the pill shows. Changes are animated.
    private enum Phase: Equatable {
        /// `symbol`: the mode's symbol (pencil, globe), nil for dictation.
        case listening(locked: Bool, symbol: String?), transcribing, polishing(symbol: String)
        case notice(String), none
    }

    private var phase: Phase {
        switch controller.state {
        case .recording:
            return .listening(locked: controller.recordingMode == .locked, symbol: controller.modeSymbol)
        case .transcribing:
            return controller.isPolishing ? .polishing(symbol: controller.modeSymbol ?? "sparkles") : .transcribing
        default:
            if let notice = controller.pillNotice { return .notice(notice) }
            return .none
        }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .listening(let locked, let symbol):
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .transition(.scale.combined(with: .opacity))
                }
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .transition(.scale.combined(with: .opacity))
                }
                WaveformView(levels: levels.values)
                if !live.text.isEmpty {
                    LiveTextView(text: live.text)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: live.text.isEmpty)
            .transition(.opacity)
        case .transcribing:
            PulsingDots()
                .frame(width: 60)
                .transition(.opacity)
        case .polishing(let symbol):
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .symbolEffect(.pulse)
                PulsingDots()
            }
            .frame(width: 60)
            .transition(.opacity)
        case .notice(let text):
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .fixedSize()
                .transition(.opacity)
        case .none:
            Color.clear.frame(width: 60, height: 1)
        }
    }
}

/// The words heard so far, on one line. When the line is full, the newest words stay
/// visible and the oldest slide out on the left.
struct LiveTextView: View {
    let text: String

    /// The pill grows with the text up to this width, so it never covers half the screen.
    static let maxWidth: CGFloat = 280

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))
            .lineLimit(1)
            .truncationMode(.head)
            .frame(maxWidth: Self.maxWidth, alignment: .trailing)
    }
}

/// Three dots that fade in and out one after another.
struct PulsingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3) { i in
                    let wave = (sin(t * 6 - Double(i) * 0.9) + 1) / 2 // 0...1
                    Circle()
                        .fill(.white)
                        .frame(width: 5, height: 5)
                        .opacity(0.3 + 0.7 * wave)
                        .scaleEffect(0.8 + 0.25 * wave)
                }
            }
        }
    }
}
