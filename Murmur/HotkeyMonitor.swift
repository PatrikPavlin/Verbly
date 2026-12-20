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
}

/// Watches one modifier key system-wide and reports press and release.
///
/// Modifier keys (Option, Fn, Control) do not produce normal key-down events. They
/// produce `flagsChanged` events, so we listen for those with a `CGEventTap`.
/// Needs the Input Monitoring permission.
final class HotkeyMonitor {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?

    /// Can be changed while the tap is running; the next key event uses the new key.
    var key: PushToTalkKey = .rightOption {
        didSet { isDown = false }
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isDown = false

    /// Returns false if the tap could not be created (Input Monitoring not granted yet).
    func start() -> Bool {
        stop() // never install a second tap if start() runs again

        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()

            // macOS disables taps that are slow. Turn it back on.
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = monitor.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            if type == .flagsChanged {
                monitor.handle(event)
            }
            return Unmanaged.passUnretained(event) // listen only, never swallow keys
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isDown = false
    }

    deinit { stop() }

    private func handle(_ event: CGEvent) {
        guard event.getIntegerValueField(.keyboardEventKeycode) == key.keyCode else { return }
        let down = event.flags.contains(key.flag)

        if down && !isDown {
            isDown = true
            DispatchQueue.main.async { self.onPress?() }
        } else if !down && isDown {
            isDown = false
            DispatchQueue.main.async { self.onRelease?() }
        }
    }
}
