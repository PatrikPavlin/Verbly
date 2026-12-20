import AppKit

/// Short, quiet macOS system sounds for start, stop, cancel and hands-free lock. Turned on and off in Settings.
@MainActor
enum DictationSound {
    case start, stop, cancel, lock

    private var name: NSSound.Name {
        switch self {
        case .start:  return "Tink"
        case .stop:   return "Pop"
        case .cancel: return "Funk"
        case .lock:   return "Morse"
        }
    }

    private static var cache: [NSSound.Name: NSSound] = [:]

    func play() {
        let sound: NSSound
        if let cached = Self.cache[name] {
            sound = cached
        } else if let loaded = NSSound(named: name) {
            loaded.volume = 0.35
            Self.cache[name] = loaded
            sound = loaded
        } else {
            return // sound missing on this macOS version: stay silent
        }
        sound.stop() // a sound that is still playing would otherwise ignore play()
        sound.play()
    }
}
