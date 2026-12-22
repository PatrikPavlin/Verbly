import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What the share card says. Separate from how it looks, so it can be tested.
/// App names are left out on purpose: a card people post should not tell which apps they use.
struct ShareCardContent: Equatable {
    struct Fact: Equatable, Identifiable {
        let value: String
        let label: String
        var id: String { label }
    }

    let range: String
    /// The big number: the time saved, or the words while that is still under a minute.
    let headline: String
    let caption: String
    let facts: [Fact]
    /// Words per bar, oldest first, for the waveform.
    let bars: [Int]
    /// The text for a post.
    let post: String

    static let link = "github.com/PatrikPavlin/Verbly"
    static let tagline = "Free, offline dictation for Mac"

    init(stats: DictationStats, range: DictationStats.Range, typingSpeed: Int,
         now: Date = Date(), calendar: Calendar = .current) {
        let sum = stats.summary(range, now: now, calendar: calendar)
        let saved = sum.secondsSaved(typingSpeed: typingSpeed)
        let savedText = DictationStats.format(seconds: saved)
        let showsTime = saved >= 60
        let words = DictationStats.format(sum.words)

        self.range = range.title
        headline = showsTime ? savedText : words
        caption = showsTime ? "saved by talking instead of typing" : "words typed by talking"
        bars = stats.bars(range, now: now, calendar: calendar).map(\.words)

        var facts: [Fact] = []
        if showsTime { facts.append(Fact(value: words, label: "words dictated")) }
        if let speed = sum.speakingSpeed {
            facts.append(Fact(value: DictationStats.format(speed), label: "words a minute"))
        }
        let streak = stats.currentStreak(now: now, calendar: calendar)
        if streak >= 2 { facts.append(Fact(value: DictationStats.days(streak), label: "in a row")) }
        facts.append(Fact(value: DictationStats.format(sum.dictations),
                          label: sum.dictations == 1 ? "dictation" : "dictations"))
        self.facts = Array(facts.prefix(3))

        let period = switch range {
        case .week:  " in the last 7 days"
        case .month: " in the last 30 days"
        case .all:   ""
        }
        let claim = showsTime
            ? "Talking instead of typing saved me \(savedText)\(period)."
            : "I typed \(words) words by talking\(period)."
        post = "\(claim) \(Self.tagline): https://\(Self.link)"
    }
}

/// The picture people post on X or Reddit: a dark glass panel over soft light, 1200 x 675.
///
/// The glass is painted with gradients. Real glass and materials take their look from what is
/// behind the window, so they come out empty when a view is rendered to an image.
struct ShareCardView: View {
    let content: ShareCardContent

    static let size = CGSize(width: 1200, height: 675)

    var body: some View {
        ZStack {
            backdrop
            panel
                .padding(52)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .foregroundStyle(Theme.ink)
        .environment(\.colorScheme, .dark)
    }

    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: [Theme.raised, Theme.base], startPoint: .top, endPoint: .bottom)
            glow(Color(red: 0.55, green: 0.67, blue: 1.0).opacity(0.75), radius: 420, x: 1070, y: 50)
            glow(Color(red: 0.92, green: 0.92, blue: 0.96).opacity(0.46), radius: 420, x: 80, y: 650)
            glow(Color(red: 0.47, green: 0.55, blue: 0.86).opacity(0.38), radius: 340, x: 840, y: 670)
        }
    }

    private func glow(_ color: Color, radius: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        // Fades out slowly at the end, so the light has no visible edge.
        let stops = stride(from: 0.0, through: 1.0, by: 0.1).map { at in
            Gradient.Stop(color: color.opacity(pow(1 - at, 2)), location: at)
        }
        return RadialGradient(stops: stops, center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 2)
            .position(x: x, y: y)
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 44, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            header
            HStack(spacing: 40) {
                headline
                ShareWaveform(values: content.bars)
                    .frame(width: 330, height: 190)
            }
            .padding(.top, 30)
            Spacer(minLength: 0)
            Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
            facts
                .padding(.top, 22)
            footer
                .padding(.top, 22)
        }
        .padding(.horizontal, 52)
        .padding(.top, 42)
        .padding(.bottom, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                shape.fill(LinearGradient(colors: [Color(white: 0.06).opacity(0.58), Color(white: 0.035).opacity(0.78)],
                                          startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.5), radius: 25, y: 22)
                shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.13), location: 0),
                                                  .init(color: .white.opacity(0.02), location: 0.32),
                                                  .init(color: .clear, location: 0.6)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0),
                                                          .init(color: .white.opacity(0.08), location: 0.4),
                                                          .init(color: .white.opacity(0.08), location: 0.65),
                                                          .init(color: .white.opacity(0.30), location: 1)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 1.5)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 72, height: 72)
                .padding(-7) // the icon has empty space around it
            Text("Verbly")
                .font(.system(size: 32, weight: .semibold))
            Spacer()
            Text(content.range)
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 20)
                .padding(.vertical, 9)
                .background(Capsule().fill(.white.opacity(0.09)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The largest size that fits. Not minimumScaleFactor: that shrank the number to
            // half its size with plenty of room left.
            ViewThatFits(in: .horizontal) {
                ForEach([112, 96, 80, 60], id: \.self) { (size: CGFloat) in
                    Text(content.headline)
                        .font(.system(size: size, weight: .bold))
                        .tracking(-size * 0.025)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            Text(content.caption)
                .font(.system(size: 29))
                .foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var facts: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(content.facts) { fact in
                VStack(alignment: .leading, spacing: 4) {
                    Text(fact.value)
                        .font(.system(size: 46, weight: .semibold))
                    Text(fact.label)
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var footer: some View {
        HStack {
            Text(ShareCardContent.tagline)
            Spacer()
            Text(ShareCardContent.link)
        }
        .font(.system(size: 20))
        .foregroundStyle(.white.opacity(0.55))
    }
}

/// Your days drawn as a voice wave, like the app icon. Newer days are brighter. The heights
/// follow a square root, which keeps quiet days visible: this is a picture, not the chart
/// to read numbers from (that one is in Settings > Stats).
private struct ShareWaveform: View {
    let values: [Int]

    var body: some View {
        GeometryReader { area in
            let step = area.size.width / CGFloat(max(1, values.count))
            let width = min(24, step * 0.64)
            let most = CGFloat(max(1, values.max() ?? 1))
            HStack(spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, words in
                    let age = Double(index) / Double(max(1, values.count - 1))
                    Capsule()
                        .fill(Theme.ink.opacity(words > 0 ? 0.35 + 0.60 * age : 0.22))
                        .frame(width: width,
                               height: words > 0
                                   ? max(width * 2, sqrt(CGFloat(words) / most) * area.size.height)
                                   : width)
                        .frame(width: step, height: area.size.height)
                }
            }
        }
    }
}

/// Turns the card into a picture and hands it out: clipboard, file, X or Reddit.
@MainActor
enum ShareCardExport {
    /// A PNG of 2400 x 1350 pixels.
    static func png(_ content: ShareCardContent) -> Data? {
        let renderer = ImageRenderer(content: ShareCardView(content: content))
        renderer.scale = 2
        renderer.isOpaque = true
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    static func copy(_ content: ShareCardContent) -> Bool {
        guard let png = png(content) else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setData(png, forType: .png)
    }

    /// Asks where to save the PNG. `done` gets what to tell the user, or nil if they cancelled.
    static func save(_ content: ShareCardContent, done: @escaping (String?) -> Void) {
        guard let png = png(content) else {
            done(failed)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Verbly stats.png"
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else {
                done(nil)
                return
            }
            do {
                try png.write(to: url, options: .atomic)
                done("Saved as \(url.lastPathComponent).")
            } catch {
                done("Could not save the card: \(error.localizedDescription)")
            }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            panel.begin(completionHandler: finish)
        }
    }

    static let failed = "Could not make the picture. Please try again."

    enum Site {
        case x, reddit

        /// The site's own "new post" page with the text filled in. Neither site takes a
        /// picture from a link, so the card goes on the clipboard and you paste it.
        func postURL(for content: ShareCardContent) -> URL? {
            var parts: URLComponents?
            switch self {
            case .x:
                parts = URLComponents(string: "https://x.com/intent/post")
                parts?.queryItems = [URLQueryItem(name: "text", value: content.post)]
            case .reddit:
                parts = URLComponents(string: "https://www.reddit.com/submit")
                parts?.queryItems = [URLQueryItem(name: "type", value: "IMAGE"),
                                     URLQueryItem(name: "title", value: content.post)]
            }
            return parts?.url
        }
    }

    /// Copies the card and opens the site in the browser. Nothing is posted until you do it there.
    static func post(_ content: ShareCardContent, to site: Site) -> Bool {
        guard let url = site.postURL(for: content), copy(content) else { return false }
        return NSWorkspace.shared.open(url)
    }
}
