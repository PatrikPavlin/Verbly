import AppKit
import SwiftUI

/// Verbly's look: matte black and soft white, like the app icon, with dark Liquid Glass.
///
/// Real Liquid Glass (`glassEffect`) is only on macOS 26. On macOS 14 and 15 the same
/// views fall back to a dark blur with a thin light edge, so the app still looks the same family.
///
/// Where glass goes, following Apple's guidance: glass is for things that float above
/// everything else (the pill, the Settings sidebar). Cards inside a window use a soft
/// fill instead, because glass on glass gets muddy.
enum Theme {
    /// The icon's bars (#F2F2F0).
    static let ink = Color(red: 0.949, green: 0.949, blue: 0.941)
    /// The icon's background, top and bottom (#1A1A1C, #0B0B0C).
    static let raised = Color(red: 0.102, green: 0.102, blue: 0.110)
    static let base = Color(red: 0.043, green: 0.043, blue: 0.047)

    static let secondaryText = Color.white.opacity(0.58)
    static let tertiaryText = Color.white.opacity(0.38)
    static let hairline = Color.white.opacity(0.08)
    static let cardFill = Color.white.opacity(0.045)

    // Status colours, a little softer than the system ones so they sit well on black.
    static let ready = Color(red: 0.40, green: 0.85, blue: 0.56)
    static let busy = Color(red: 0.55, green: 0.70, blue: 1.00)
    static let listening = Color(red: 1.00, green: 0.42, blue: 0.40)
    static let warning = Color(red: 1.00, green: 0.75, blue: 0.35)
    static let danger = Color(red: 1.00, green: 0.45, blue: 0.42)

    static let darkAppearance = NSAppearance(named: .darkAqua)
}

// MARK: Glass

extension View {
    /// A dark Liquid Glass surface in `shape`. `tint` is how much black is mixed in:
    /// more keeps white text readable over a bright background.
    @ViewBuilder
    func darkGlass<S: Shape>(in shape: S, tint: Double = 0.35, shadow: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.tint(.black.opacity(tint)), in: shape)
        } else {
            self.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Color.black.opacity(0.25 + tint))
                    shape.stroke(
                        LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.05)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(shadow ? 0.35 : 0), radius: 10, y: 4)
            }
        }
    }

    /// A soft card inside a window: a faint white fill and a hairline edge.
    func insetCard(cornerRadius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(shape.fill(Theme.cardFill))
            .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
    }

    /// A text field on a dark card: plain, with a soft rounded box.
    func glassField() -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return self
            .textFieldStyle(.plain)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(shape.fill(Color.white.opacity(0.06)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
    }

    /// A pop-up menu picker that takes only the room it needs, for the right side of a row.
    func compactMenuPicker() -> some View {
        self.labelsHidden().pickerStyle(.menu).fixedSize()
    }
}

/// The background of the Settings window: the desktop blurred behind it, then darkened
/// towards the icon's matte black, with a faint light in the top corner.
struct WindowBackdrop: View {
    var body: some View {
        ZStack {
            VisualEffectBackground(material: .underWindowBackground)
            LinearGradient(colors: [Theme.raised.opacity(0.78), Theme.base.opacity(0.92)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [.white.opacity(0.07), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

/// An NSVisualEffectView that blurs what is behind the window.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = Theme.darkAppearance
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}

// MARK: Small parts shared by Settings and the menu

/// A key name in a small rounded box, like a key on the keyboard.
struct KeyCap: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
    }
}

/// A small coloured dot, softly pulsing while `pulsing` is true (while listening).
struct StatusDot: View {
    let color: Color
    var pulsing = false
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.7), radius: 3)
            .opacity(pulsing && on ? 0.35 : 1)
            .animation(pulsing ? .easeInOut(duration: 0.7).repeatForever(autoreverses: true) : .default, value: on)
            .onAppear { on = pulsing }
            .onChange(of: pulsing) { on = pulsing }
    }
}

/// A button with a soft fill that lights up a little on hover, for the menu and Settings.
struct SoftButtonStyle: ButtonStyle {
    var prominent = false
    var destructive = false

    func makeBody(configuration: Configuration) -> some View {
        SoftButtonBody(configuration: configuration, prominent: prominent, destructive: destructive)
    }

    private struct SoftButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let destructive: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            let base = prominent ? 0.16 : 0.07
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(destructive ? Theme.danger : Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(shape.fill(Color.white.opacity(configuration.isPressed ? base + 0.10
                                                           : hovering ? base + 0.05 : base)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
        }
    }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
    static var softProminent: SoftButtonStyle { SoftButtonStyle(prominent: true) }
    static var softDestructive: SoftButtonStyle { SoftButtonStyle(destructive: true) }
}

/// Holds the window a view is in, without making SwiftUI redraw when it is set.
final class WindowRef {
    weak var window: NSWindow?
}

/// Puts the window this view is in into `ref`.
struct WindowReader: NSViewRepresentable {
    let ref: WindowRef

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in ref.window = view?.window }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if ref.window == nil {
            DispatchQueue.main.async { [weak view] in ref.window = view?.window }
        }
    }
}
