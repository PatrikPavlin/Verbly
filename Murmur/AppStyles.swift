import AppKit

/// The tone the AI cleanup uses, picked from the app you are dictating into.
/// The app is read when you press the key, not when the text is pasted.
enum AppStyles {
    static let neutral = "neutral, as written by the speaker"

    private static let casual = "casual and friendly, like a chat message; no full stop after a single short sentence"
    private static let email = "clear and polite, like an email; keep greetings and sign-offs the speaker said"
    private static let code = "technical; keep code names, file names and commands exactly as spoken"
    private static let notes = "plain and tidy, like personal notes; use a list when the speaker lists things"

    private static let table: [String: String] = [
        // Chat
        "com.apple.MobileSMS": casual,
        "com.tinyspeck.slackmacgap": casual,
        "net.whatsapp.WhatsApp": casual,
        "ru.keepcoder.Telegram": casual,
        "com.hnc.Discord": casual,
        "com.facebook.archon": casual,          // Messenger
        "com.microsoft.teams2": casual,
        // Email
        "com.apple.mail": email,
        "com.microsoft.Outlook": email,
        "com.readdle.smartemail-Mac": email,    // Spark
        "com.superhuman.electron": email,
        // Code
        "com.apple.dt.Xcode": code,
        "com.microsoft.VSCode": code,
        "com.todesktop.230313mzl4w4u92": code,  // Cursor
        "dev.zed.Zed": code,
        "com.apple.Terminal": code,
        "com.googlecode.iterm2": code,
        "com.mitchellh.ghostty": code,
        "dev.warp.Warp-Stable": code,
        // Notes
        "com.apple.Notes": notes,
        "md.obsidian": notes,
        "notion.id": notes,
        "com.apple.reminders": notes,
    ]

    static func style(for bundleID: String) -> String {
        table[bundleID] ?? neutral
    }

    static var frontmostBundleID: String {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    }
}
