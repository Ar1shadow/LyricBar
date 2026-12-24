import AudioToolbox
import CoreAudio
import Foundation

struct AudioTapError: Error, CustomStringConvertible {
    let step: String
    let status: OSStatus
    var description: String { "\(step): \(status)" }
}

/// Reads the sound of Music while it keeps playing as usual. macOS asks the user the first time.
/// The system reports no error when the user refuses: the sound is then silent.
///
/// All state is used only on `queue`, which is what makes `@unchecked Sendable` sound.
final class MusicAudioTap: @unchecked Sendable {
    private let queue = DispatchQueue(label: "LyricBar.audio", qos: .userInitiated)
    private let onAudio: @Sendable (_ mono: [Float], _ sampleRate: Double, _ startedAt: Date) -> Void

    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var procedure: AudioDeviceIOProcID?
    private var outputListener: AudioObjectPropertyListenerBlock?

    /// `onAudio` is called on a background queue. `startedAt` is when the first sample was played.
    init(onAudio: @escaping @Sendable (_ mono: [Float], _ sampleRate: Double, _ startedAt: Date) -> Void) {
        self.onAudio = onAudio
    }

    /// Returns at once. Core Audio keeps the caller waiting for as long as the user is being asked for permission.
    func start(onFailure: @escaping @Sendable (any Error) -> Void) {
        queue.async { [self] in
            guard outputListener == nil else { return }
            // The clock of the old output stops when the user switches to headphones, for example.
            let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, outputListener != nil else { return }
                disconnect()
                do { try connect() } catch { onFailure(error) }
            }
            var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, listener)
            outputListener = listener
            do { try connect() } catch { onFailure(error) }
        }
    }

    func stop() {
        queue.async { [self] in
            if let outputListener {
                var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice)
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, outputListener)
            }
            outputListener = nil
            disconnect()
        }
    }

    private func connect() throws {
        do {
            let description = CATapDescription()
            description.name = "LyricBar"
            description.isPrivate = true
            description.isMixdown = true
            description.isMono = true
            description.muteBehavior = .unmuted
            description.bundleIDs = ["com.apple.Music"]
            // Keeps working when Music is quit and opened again.
            description.isProcessRestoreEnabled = true
            try Self.check("create tap", AudioHardwareCreateProcessTap(description, &tap))

            let format: AudioStreamBasicDescription = try Self.read(kAudioTapPropertyFormat, of: tap, initial: .init())
            let output: AudioObjectID = try Self.read(kAudioHardwarePropertyDefaultOutputDevice,
                                                      of: AudioObjectID(kAudioObjectSystemObject), initial: 0)
            let outputUID = try Self.read(kAudioDevicePropertyDeviceUID, of: output, initial: "" as CFString) as String
            let aggregate: [String: Any] = [
                kAudioAggregateDeviceNameKey: "LyricBar",
                kAudioAggregateDeviceUIDKey: "local.lyricbar.\(UUID().uuidString)",
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
                kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
            ]
            try Self.check("create device", AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device))
            let sampleRate = format.mSampleRate
            try Self.check("create callback", AudioDeviceCreateIOProcIDWithBlock(&procedure, device, queue) { [onAudio] _, input, time, _, _ in
                // The tap comes after the inputs of the output device itself, such as the microphone of a headset.
                guard let buffer = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).last,
                      let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return }
                let channels = max(Int(buffer.mNumberChannels), 1)
                let frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / channels
                let mono = (0..<frames).map { frame in
                    (0..<channels).reduce(Float(0)) { $0 + data[frame * channels + $1] } / Float(channels)
                }
                let age = AudioConvertHostTimeToNanos(AudioGetCurrentHostTime() &- time.pointee.mHostTime)
                let isPlausible = time.pointee.mHostTime != 0 && time.pointee.mHostTime <= AudioGetCurrentHostTime()
                onAudio(mono, sampleRate, Date().addingTimeInterval(isPlausible ? -Double(age) / 1e9 : 0))
            })
            try Self.check("start", AudioDeviceStart(device, procedure))
        } catch {
            disconnect()
            throw error
        }
    }

    private func disconnect() {
        if device != kAudioObjectUnknown {
            if let procedure {
                AudioDeviceStop(device, procedure)
                AudioDeviceDestroyIOProcID(device, procedure)
            }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        procedure = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Core Audio properties

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func check(_ step: String, _ status: OSStatus) throws {
        if status != noErr { throw AudioTapError(step: step, status: status) }
    }

    private static func read<Value>(_ selector: AudioObjectPropertySelector, of object: AudioObjectID, initial: Value) throws -> Value {
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        var address = address(selector)
        try check("read \(selector)", withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        })
        return value
    }
}
