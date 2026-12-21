import AVFoundation
import AudioToolbox
import CoreAudio

/// Records the microphone as 16 kHz, mono, Float32 samples (the format Whisper wants).
/// Your mic records at 44.1 or 48 kHz, so we convert on the fly.
final class AudioRecorder {
    enum RecorderError: LocalizedError {
        case noInputDevice
        case converterFailed

        var errorDescription: String? {
            switch self {
            case .noInputDevice:   return "No microphone found. Connect one, or pick another in Verbly Settings > General > Microphone."
            case .converterFailed: return "Could not convert the microphone audio to 16 kHz."
            }
        }
    }

    private var engine: AVAudioEngine?
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: 16_000, channels: 1,
                                       interleaved: false)!
    private var samples: [Float] = []
    private let lock = NSLock()

    /// Called with a 0...1 loudness value, for the waveform. Runs on the audio thread.
    var onLevel: ((Float) -> Void)?

    /// The mic chosen in Settings, by its Core Audio UID. nil = the macOS default input.
    /// If that mic is not connected, the macOS default input is used instead.
    var microphoneUID: String?

    func start() throws {
        _ = stop() // in case a previous recording is still running

        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()

        // A fresh engine per recording picks up the current input device
        // (for example after plugging in a headset).
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // Must happen before reading the format, which depends on the device.
        useChosenMicrophone(on: input)
        let inputFormat = input.outputFormat(forBus: 0)

        // With no input device the format is 0 Hz / 0 channels, and installTap would crash.
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }
        guard let converter = AVAudioConverter(from: inputFormat, to: target) else {
            throw RecorderError.converterFailed
        }

        // The converter is captured by the tap (audio thread) instead of being a
        // shared property, so stop() on the main thread can never race with it.
        input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            self?.process(buffer, with: converter)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        self.engine = engine
    }

    /// Points the engine's input at the mic chosen in Settings. AVAudioEngine always
    /// starts on the macOS default input; on the Mac the device is a property of its audio unit.
    private func useChosenMicrophone(on input: AVAudioInputNode) {
        guard let uid = microphoneUID,
              var deviceID = Microphones.deviceID(forUID: uid), // nil if it is unplugged
              let unit = input.audioUnit
        else { return }
        let status = AudioUnitSetProperty(unit,
                                          kAudioOutputUnitProperty_CurrentDevice,
                                          kAudioUnitScope_Global, 0,
                                          &deviceID,
                                          UInt32(MemoryLayout<AudioDeviceID>.size))
        if status != noErr {
            NSLog("Verbly: could not switch to the chosen microphone (error \(status)), using the default input")
        }
    }

    /// Stops recording and returns everything recorded since `start()`.
    func stop() -> [Float] {
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil

        lock.lock(); defer { lock.unlock() }
        return samples
    }

    /// A copy of what was recorded so far, from sample `start` on, while still recording.
    /// For streaming transcription. Empty if `start` is past the end.
    func samples(from start: Int) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        guard start < samples.count else { return [] }
        return Array(samples[max(0, start)...])
    }

    private func process(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter) {
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 512
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }

        // Feed this one buffer to the converter, then tell it "no more data for now".
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = out.floatChannelData?[0] else { return }

        let n = Int(out.frameLength)
        guard n > 0 else { return }
        let chunk = Array(UnsafeBufferPointer(start: channel, count: n))

        lock.lock(); samples.append(contentsOf: chunk); lock.unlock()

        // Loudness for the UI (RMS, boosted so quiet speech is visible).
        let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(n))
        onLevel?(min(1, rms * 8))
    }
}
