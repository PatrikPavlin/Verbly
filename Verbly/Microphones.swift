import CoreAudio
import Foundation

/// A microphone (audio input device) on this Mac.
///
/// `uid` is what Verbly saves: it stays the same across restarts and replugging,
/// while `id` (the Core Audio device number) can change.
struct Microphone: Identifiable, Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String
}

/// Lists the Mac's microphones with Core Audio and keeps the list current as
/// devices are plugged in and out. The Settings picker reads `all`.
@MainActor
final class Microphones: ObservableObject {
    @Published private(set) var all: [Microphone] = []
    /// The name of the macOS default input (System Settings > Sound > Input).
    @Published private(set) var defaultName: String?

    init() {
        refresh()

        // Re-list whenever a device is added or removed (a headset, AirPods, a USB mic)
        // or the default input changes. Verbly lives until it quits, so these stay on.
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject),
                                                &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.refresh()
                }
            }
        }
    }

    func refresh() {
        let found = Self.inputDevices()
        if found != all { all = found }
        let name = Self.systemDefaultName()
        if name != defaultName { defaultName = name }
    }

    // MARK: Core Audio lookups (usable from any thread)

    /// Every device that can record, in the order Core Audio lists them.
    nonisolated static func inputDevices() -> [Microphone] {
        var address = Self.address(kAudioHardwarePropertyDevices)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }

        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }

        return ids.compactMap { id in
            guard inputChannelCount(of: id) > 0,
                  let uid = string(kAudioDevicePropertyDeviceUID, of: id),
                  let name = string(kAudioObjectPropertyName, of: id)
            else { return nil }
            return Microphone(id: id, uid: uid, name: name)
        }
    }

    /// The current device number for a saved UID, or nil if that mic is not connected.
    nonisolated static func deviceID(forUID uid: String) -> AudioDeviceID? {
        inputDevices().first { $0.uid == uid }?.id
    }

    /// The mic chosen in System Settings > Sound > Input.
    nonisolated static func systemDefaultName() -> String? {
        var address = Self.address(kAudioHardwarePropertyDefaultInputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                         &address, 0, nil, &size, &id) == noErr, id != 0
        else { return nil }
        return string(kAudioObjectPropertyName, of: id)
    }

    private nonisolated static func inputChannelCount(of id: AudioDeviceID) -> Int {
        var address = Self.address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }

        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size),
                                                   alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, raw) == noErr else { return 0 }

        let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private nonisolated static func string(_ selector: AudioObjectPropertySelector,
                                           of id: AudioDeviceID) -> String? {
        var address = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              let value
        else { return nil }
        return value.takeRetainedValue() as String
    }

    private nonisolated static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                   mElement: kAudioObjectPropertyElementMain)
    }
}
