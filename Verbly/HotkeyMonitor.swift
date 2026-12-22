import Cocoa
import CoreGraphics

/// A modifier key used for push-to-talk.
///
/// `flag` is the device-dependent bit for that one physical key (from IOLLEvent.h), so
/// Right Option is tracked on its own even while Left Option is also held.
/// The Fn/Globe key has no such bit, so it uses the normal `.maskSecondaryFn`.
struct PushToTalkKey: Equatable {
    /// Stable name used to save the choice in UserDefaults.
    let id: String
    let name: String
    let keyCode: Int64
    let flag: CGEventFlags

    static let rightOption  = PushToTalkKey(id: "rightOption",  name: "Right Option",  keyCode: 61, flag: CGEventFlags(rawValue: 0x0000_0040)) // NX_DEVICERALTKEYMASK
    static let rightCommand = PushToTalkKey(id: "rightCommand", name: "Right Command", keyCode: 54, flag: CGEventFlags(rawValue: 0x0000_0010)) // NX_DEVICERCMDKEYMASK
    static let rightControl = PushToTalkKey(id: "rightControl", name: "Right Control", keyCode: 62, flag: CGEventFlags(rawValue: 0x0000_2000)) // NX_DEVICERCTLKEYMASK
    /// To use Fn: System Settings > Keyboard > "Press 🌐 key to" > Do Nothing.
    static let fn           = PushToTalkKey(id: "fn",           name: "Fn",            keyCode: 63, flag: .maskSecondaryFn)

    static let all: [PushToTalkKey] = [.rightOption, .rightCommand, .rightControl, .fn]

    static func with(id: String?) -> PushToTalkKey? {
        all.first { $0.id == id }
    }

    /// The voice edit key: the saved choice, unless it is the dictation key (then the
    /// default). Right Command by default, or Right Option when Right Command dictates.
    static func editKey(savedID: String?, dictationKey: PushToTalkKey) -> PushToTalkKey {
        if let saved = with(id: savedID), saved != dictationKey { return saved }
        return dictationKey == .rightCommand ? .rightOption : .rightCommand
    }

    /// The translate key: the saved choice, unless another role has it (then the first free
    /// key). Right Control by default.
    static func translateKey(savedID: String?, taken: [PushToTalkKey]) -> PushToTalkKey {
        if let saved = with(id: savedID), !taken.contains(saved) { return saved }
        let order: [PushToTalkKey] = [.rightControl, .rightCommand, .rightOption, .fn]
        return order.first { !taken.contains($0) } ?? .rightControl
    }
}

/// Which key was pressed: the push-to-talk key, the voice edit key or the translate key.
enum HotkeyRole: CaseIterable {
    case dictate, edit, translate

    /// The action's name in Settings.
    var title: String {
        switch self {
        case .dictate:   return "Dictation"
        case .edit:      return "Voice edit"
        case .translate: return "Translate"
        }
    }
}

/// The key of each action. No two actions ever have the same key.
struct HotkeyAssignment: Equatable {
    var dictate: PushToTalkKey
    var edit: PushToTalkKey
    var translate: PushToTalkKey

    subscript(role: HotkeyRole) -> PushToTalkKey {
        get {
            switch role {
            case .dictate:   return dictate
            case .edit:      return edit
            case .translate: return translate
            }
        }
        set {
            switch role {
            case .dictate:   dictate = newValue
            case .edit:      edit = newValue
            case .translate: translate = newValue
            }
        }
    }

    /// The other action that already uses `key`, so `role` cannot have it. An action that is
    /// turned off (not in `active`) does not hold on to its key.
    func action(using key: PushToTalkKey, besides role: HotkeyRole, active: Set<HotkeyRole>) -> HotkeyRole? {
        HotkeyRole.allCases.first { $0 != role && active.contains($0) && self[$0] == key }
    }

    /// The keys after picking `key` for `role`, or nil if another action uses it. If the key
    /// belonged to an action that is turned off, that one gets the old key of `role`, so
    /// turning it on later never gives two actions the same key.
    func picking(_ key: PushToTalkKey, for role: HotkeyRole, active: Set<HotkeyRole>) -> HotkeyAssignment? {
        guard action(using: key, besides: role, active: active) == nil else { return nil }
        var new = self
        if let off = HotkeyRole.allCases.first(where: { $0 != role && self[$0] == key }) {
            new[off] = self[role]
        }
        new[role] = key
        return new
    }
}

/// Marks the key presses Verbly posts itself (Cmd+C, Cmd+V, Return), so the key tap
/// never mistakes them for a shortcut typed while a key is held.
enum SyntheticEvent {
    static let marker: Int64 = 0x5665_726C // "Verl"

    static func isOurs(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.eventSourceUserData) == marker
    }
}

/// Watches the push-to-talk key (and the voice edit and translate keys, if on) system-wide
/// and reports press and release. Only one of them counts at a time: the first one pressed.
///
/// Modifier keys (Option, Fn, Control) do not produce normal key-down events. They
/// produce `flagsChanged` events, so we listen for those with a `CGEventTap`.
/// Needs the Input Monitoring permission.
///
/// Only while the key is held, a second tap also sees normal keys:
/// - Esc cancels the dictation. Verbly keeps the Esc to itself, so the app you are typing
///   in does not also get it. (Changing events needs the Accessibility permission.)
/// - Any other key means the modifier was part of a shortcut (Option+arrow, Option+e for
///   an accent), so the dictation is dropped quietly and the key goes to the app as usual.
/// Verbly never sees your typing while the key is up, except for Esc in hands-free mode
/// (`watchesEscape`), where other keys still go straight to the app.
final class HotkeyMonitor {
    var onPress: ((HotkeyRole) -> Void)?
    var onRelease: ((HotkeyRole) -> Void)?
    /// Esc was pressed while the key is held.
    var onCancel: (() -> Void)?
    /// Another key was pressed while the key is held: a shortcut, not a dictation.
    var onOtherKey: (() -> Void)?

    /// Can be changed while the tap is running; the next key event uses the new key.
    var key: PushToTalkKey = .rightOption {
        didSet {
            held = nil
            updateKeyTap()
        }
    }

    /// The voice edit key, or nil when voice edit is off. Never the same as `key`.
    var editKey: PushToTalkKey? {
        didSet {
            held = nil
            updateKeyTap()
        }
    }

    /// The translate key, or nil when translate mode is off. Never the same as the others.
    var translateKey: PushToTalkKey? {
        didSet {
            held = nil
            updateKeyTap()
        }
    }

    /// Hands-free mode: Esc cancels even though the key is up. Other keys are not touched.
    var watchesEscape = false {
        didSet { updateKeyTap() }
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// The second tap, for Esc and other keys. Exists only while the key is held.
    private var keyTap: CFMachPort?
    private var keySource: CFRunLoopSource?
    /// The key that is held right now, and what it is for.
    private var held: (key: PushToTalkKey, role: HotkeyRole)?
    private var isDown: Bool { held != nil }

    private static let escapeKeyCode: Int64 = 53 // kVK_Escape

    /// Returns false if the tap could not be created (Input Monitoring not granted yet).
    func start() -> Bool {
        stop() // never install a second tap if start() runs again

        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        guard let tap = makeTap(options: .listenOnly, mask: mask) else { return false }
        self.tap = tap
        source = addToMainRunLoop(tap)
        return true
    }

    func stop() {
        watchesEscape = false
        stopKeyTap()
        remove(tap, source)
        tap = nil
        source = nil
        held = nil
    }

    deinit { stop() }

    // MARK: Taps

    /// One C callback for both taps. `refcon` is the HotkeyMonitor.
    private static let callback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS disables taps that are slow. Turn them back on.
            if let tap = monitor.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            if let tap = monitor.keyTap { CGEvent.tapEnable(tap: tap, enable: true) }
            monitor.resyncKey()
            return Unmanaged.passUnretained(event)
        case .flagsChanged:
            monitor.handleFlags(event)
            return Unmanaged.passUnretained(event) // listen only, never swallow modifier keys
        case .keyDown, .keyUp:
            return monitor.handleKey(type, event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func makeTap(options: CGEventTapOptions, mask: CGEventMask) -> CFMachPort? {
        CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: options,
            eventsOfInterest: mask,
            callback: Self.callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        )
    }

    private func addToMainRunLoop(_ tap: CFMachPort) -> CFRunLoopSource? {
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return source
    }

    private func remove(_ tap: CFMachPort?, _ source: CFRunLoopSource?) {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    /// Without the Accessibility permission this tap cannot be made; dictation still
    /// works, only Esc does not cancel.
    private func startKeyTap() {
        guard keyTap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.keyUp.rawValue)
        guard let tap = makeTap(options: .defaultTap, mask: mask) else { return }
        keyTap = tap
        keySource = addToMainRunLoop(tap)
    }

    /// The key tap runs while the key is held or while Esc is watched in hands-free mode.
    private func updateKeyTap() {
        if isDown || watchesEscape { startKeyTap() } else { stopKeyTap() }
    }

    private func stopKeyTap() {
        remove(keyTap, keySource)
        keyTap = nil
        keySource = nil
    }

    // MARK: Events (all on the main thread: both taps run on the main run loop)

    private func handleFlags(_ event: CGEvent) {
        let code = event.getIntegerValueField(.keyboardEventKeycode)

        if let held {
            // While one key is held, only its own release counts.
            guard code == held.key.keyCode, !event.flags.contains(held.key.flag) else { return }
            self.held = nil
            updateKeyTap()
            DispatchQueue.main.async { self.onRelease?(held.role) }
            return
        }

        let pressed: (key: PushToTalkKey, role: HotkeyRole)
        if code == key.keyCode {
            pressed = (key, .dictate)
        } else if let editKey, code == editKey.keyCode {
            pressed = (editKey, .edit)
        } else if let translateKey, code == translateKey.keyCode {
            pressed = (translateKey, .translate)
        } else {
            return
        }
        guard event.flags.contains(pressed.key.flag) else { return }
        held = pressed
        updateKeyTap()
        DispatchQueue.main.async { self.onPress?(pressed.role) }
    }

    /// While a tap was turned off, its events were lost. If that included the key's release,
    /// Verbly would think the key is still held and keep listening. Ask the keyboard instead.
    private func resyncKey() {
        guard let held, !CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(held.key.keyCode)) else { return }
        self.held = nil
        updateKeyTap()
        DispatchQueue.main.async { self.onRelease?(held.role) }
    }

    /// Returns nil to keep the event from the app (only Esc), or the event to pass it on.
    private func handleKey(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        guard isDown || watchesEscape, !SyntheticEvent.isOurs(event) else { return Unmanaged.passUnretained(event) }

        if event.getIntegerValueField(.keyboardEventKeycode) == Self.escapeKeyCode {
            if type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                DispatchQueue.main.async { self.onCancel?() }
            }
            return nil
        }

        // Typing during hands-free dictation is fine; only a key pressed together with the
        // held push-to-talk key is a shortcut.
        if type == .keyDown, isDown {
            DispatchQueue.main.async { self.onOtherKey?() }
        }
        return Unmanaged.passUnretained(event)
    }
}
