import AppKit

/// The sound played when dictation starts, chosen in Settings. Soft by default.
/// The custom ones are in Verbly/DictationSounds (made by design/sounds/make-sounds.py).
enum StartSound: String, CaseIterable, Identifiable {
    case soft, rise, bubble, click
    /// The macOS "Tink" sound Verbly used before.
    case tink
    /// No start sound; the stop sound still plays.
    case off

    static let `default` = StartSound.soft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft:   return "Soft"
        case .rise:   return "Rise"
        case .bubble: return "Bubble"
        case .click:  return "Click"
        case .tink:   return "Tink (old)"
        case .off:    return "None"
        }
    }

    /// The file in the app (without .wav), or the macOS sound's name. nil = no sound.
    /// NSSound(named:) looks in the app first, then in the system sounds.
    var soundName: NSSound.Name? {
        switch self {
        case .soft:   return "VerblyStartSoft"
        case .rise:   return "VerblyStartRise"
        case .bubble: return "VerblyStartBubble"
        case .click:  return "VerblyStartClick"
        case .tink:   return "Tink"
        case .off:    return nil
        }
    }

    static func with(id: String?) -> StartSound? {
        id.flatMap(StartSound.init(rawValue:))
    }
}

/// The sound played when dictation stops, chosen in Settings. Pop by default.
/// The custom ones mirror the start sounds: they go down where those go up.
enum StopSound: String, CaseIterable, Identifiable {
    /// The macOS "Pop" sound, Verbly's stop sound from the start.
    case pop
    case soft, fall, bubble, click
    /// No stop sound; the start sound still plays.
    case off

    static let `default` = StopSound.pop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pop:    return "Pop"
        case .soft:   return "Soft"
        case .fall:   return "Fall"
        case .bubble: return "Bubble"
        case .click:  return "Click"
        case .off:    return "None"
        }
    }

    /// The file in the app (without .wav), or the macOS sound's name. nil = no sound.
    var soundName: NSSound.Name? {
        switch self {
        case .pop:    return "Pop"
        case .soft:   return "VerblyStopSoft"
        case .fall:   return "VerblyStopFall"
        case .bubble: return "VerblyStopBubble"
        case .click:  return "VerblyStopClick"
        case .off:    return nil
        }
    }

    static func with(id: String?) -> StopSound? {
        id.flatMap(StopSound.init(rawValue:))
    }
}

/// Short, quiet sounds for start, stop, cancel and hands-free lock. Turned on and off in Settings.
@MainActor
enum DictationSound {
    case start(StartSound), stop(StopSound), cancel, lock

    private var name: NSSound.Name? {
        switch self {
        case .start(let sound): return sound.soundName
        case .stop(let sound):  return sound.soundName
        case .cancel: return "Funk"
        case .lock:   return "Morse"
        }
    }

    private static var cache: [NSSound.Name: NSSound] = [:]

    func play() {
        guard let name else { return }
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
