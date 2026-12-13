import AudioToolbox
import CoreAudio
import Foundation

enum AudioTapError: LocalizedError {
    case message(String)
    case status(String, OSStatus)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        case .status(let what, let code):
            return "\(what) failed (\(AudioObjects.describe(code)))"
        }
    }
}

/// One app's private process tap.
///
/// The tap silences that app on the hardware output while NotchPanel is reading it,
/// and the aggregate plays the same audio back at the slider's gain. At 100% the
/// tap is torn down, so the app plays normally and a crash returns the sound.
@available(macOS 14.2, *)
final class AppTap: @unchecked Sendable {
    let processIDs: [AudioObjectID]
    let deviceUID: String
    let state: RenderState

    private let lock = NSLock()
    private var stopped = false
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?

    init(processIDs: [AudioObjectID], device: OutputDevice, gain: Float, name: String) throws {
        let ids = processIDs.filter { $0 != 0 }
        guard !ids.isEmpty else { throw AudioTapError.message("No audio process for \(name)") }
        self.processIDs = ids
        self.deviceUID = device.uid
        self.state = RenderState(gain: gain, tapBufferOffset: device.inputStreamCount())
        do {
            try start(name: name, device: device)
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    func setGain(_ value: Float) {
        state.targetGain = min(max(value, 0), 1)
    }

    var blockPeak: Float { state.blockPeak }
    var callbackCount: UInt64 { state.frames }

    func stop() {
        lock.lock()
        if stopped {
            lock.unlock()
            return
        }
        stopped = true
        let aggregate = aggregateID
        let proc = ioProcID
        let tap = tapID
        ioProcID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        lock.unlock()

        if aggregate != AudioObjectID(kAudioObjectUnknown), let proc {
            AudioDeviceStop(aggregate, proc)
            AudioDeviceDestroyIOProcID(aggregate, proc)
        }
        if aggregate != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregate)
        }
        if tap != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tap)
        }
    }

    private func start(name: String, device: OutputDevice) throws {
        let description = CATapDescription(stereoMixdownOfProcesses: processIDs)
        description.name = "NotchPanel \(name)"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped

        var createdTap = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(description, &createdTap)
        guard tapStatus == noErr, createdTap != AudioObjectID(kAudioObjectUnknown) else {
            throw AudioTapError.status("Create process tap", tapStatus)
        }
        tapID = createdTap

        let tapUID = AudioObjects.copyString(createdTap, kAudioTapPropertyUID) ?? description.uuid.uuidString
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "NotchPanel \(name)",
            kAudioAggregateDeviceUIDKey: "app.notchpanel.aggregate.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: device.uid,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: device.uid],
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUID,
                    kAudioSubTapDriftCompensationKey: true,
                ],
            ],
        ]

        var createdAggregate = AudioObjectID(kAudioObjectUnknown)
        let aggregateStatus = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &createdAggregate)
        guard aggregateStatus == noErr, createdAggregate != AudioObjectID(kAudioObjectUnknown) else {
            throw AudioTapError.status("Create aggregate device", aggregateStatus)
        }
        aggregateID = createdAggregate
        try requireFloatFormat(createdAggregate)

        let state = self.state
        var proc: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(&proc, createdAggregate, nil) { _, input, _, output, _ in
            AppTap.render(input: input, output: output, state: state)
        }
        guard procStatus == noErr, let proc else {
            throw AudioTapError.status("Create audio callback", procStatus)
        }
        ioProcID = proc

        let startStatus = AudioDeviceStart(createdAggregate, proc)
        guard startStatus == noErr else {
            throw AudioTapError.status("Start audio", startStatus)
        }
    }

    private func requireFloatFormat(_ device: AudioDeviceID) throws {
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjects.address(
            kAudioDevicePropertyStreamFormat,
            scope: kAudioObjectPropertyScopeOutput
        )
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &asbd)
        guard status == noErr else { throw AudioTapError.status("Read stream format", status) }
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        guard asbd.mFormatID == kAudioFormatLinearPCM, isFloat, asbd.mBitsPerChannel == 32 else {
            throw AudioTapError.message("This output device is not 32-bit float, so NotchPanel cannot adjust it safely.")
        }
    }

    /// Real-time callback. No allocation, no locks, no logging.
    private static func render(
        input: UnsafePointer<AudioBufferList>,
        output: UnsafeMutablePointer<AudioBufferList>,
        state: RenderState
    ) {
        let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let outputs = UnsafeMutableAudioBufferListPointer(output)

        for buffer in outputs {
            if let data = buffer.mData {
                memset(data, 0, Int(buffer.mDataByteSize))
            }
        }

        var channelCount = 0
        for index in 0..<inputs.count {
            if index < state.tapBufferOffset { continue }
            let buffer = inputs[index]
            let channels = Int(buffer.mNumberChannels)
            guard channels > 0, let data = buffer.mData else { continue }
            let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
            let base = data.assumingMemoryBound(to: Float.self)
            for channel in 0..<channels {
                if channelCount >= state.capacity { break }
                state.channels[channelCount] = ChannelRef(data: base.advanced(by: channel), stride: channels, frames: frames)
                channelCount += 1
            }
        }

        state.frames &+= 1
        guard channelCount > 0, let frameCount = blockFrames(outputs), frameCount > 0 else {
            state.blockPeak = 0
            return
        }

        let target = state.targetGain
        let startGain = state.appliedGain
        var endGain = target
        let maxDelta: Float = 0.08
        if endGain > startGain + maxDelta { endGain = startGain + maxDelta }
        if endGain < startGain - maxDelta { endGain = startGain - maxDelta }
        state.appliedGain = endGain
        let step = (endGain - startGain) / Float(frameCount)

        var totalOutputChannels = 0
        for buffer in outputs {
            totalOutputChannels += Int(buffer.mNumberChannels)
        }

        var peak: Float = 0
        var outputChannel = 0
        for buffer in outputs {
            let outChannels = Int(buffer.mNumberChannels)
            guard outChannels > 0, let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            let frames = min(frameCount, Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * outChannels))
            for channel in 0..<outChannels {
                for frame in 0..<frames {
                    let gain = startGain + step * Float(frame + 1)
                    var sample: Float = 0
                    if totalOutputChannels == 1 && channelCount > 1 {
                        var sum: Float = 0
                        for index in 0..<channelCount {
                            sum += read(state.channels[index], frame: frame)
                        }
                        sample = (sum / Float(channelCount)) * gain
                    } else {
                        let source = sourceChannel(outputChannel: outputChannel, tapChannels: channelCount)
                        if source >= 0 {
                            sample = read(state.channels[source], frame: frame) * gain
                        }
                    }
                    if !sample.isFinite { sample = 0 }
                    sample = min(max(sample, -1), 1)
                    if outChannels == 1 {
                        data[frame] = sample
                    } else {
                        data[frame * outChannels + channel] = sample
                    }
                    let magnitude = sample < 0 ? -sample : sample
                    if magnitude > peak { peak = magnitude }
                }
                outputChannel += 1
            }
        }
        state.blockPeak = peak
    }

    private static func sourceChannel(outputChannel: Int, tapChannels: Int) -> Int {
        if outputChannel < tapChannels { return outputChannel }
        if tapChannels == 1 { return 0 }
        return -1
    }

    private static func read(_ channel: ChannelRef, frame: Int) -> Float {
        guard let data = channel.data, frame < channel.frames else { return 0 }
        let sample = data[frame * channel.stride]
        return sample.isFinite ? sample : 0
    }

    private static func blockFrames(_ outputs: UnsafeMutableAudioBufferListPointer) -> Int? {
        var frames: Int?
        for buffer in outputs {
            let channels = Int(buffer.mNumberChannels)
            guard channels > 0 else { continue }
            let count = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
            frames = min(frames ?? count, count)
        }
        return frames
    }
}

struct ChannelRef {
    var data: UnsafePointer<Float>?
    var stride: Int
    var frames: Int
}

final class RenderState {
    var targetGain: Float
    var appliedGain: Float
    var blockPeak: Float = 0
    var tapBufferOffset: Int
    var frames: UInt64 = 0
    let channels: UnsafeMutablePointer<ChannelRef>
    let capacity = 16

    init(gain: Float, tapBufferOffset: Int) {
        targetGain = gain
        appliedGain = gain
        self.tapBufferOffset = tapBufferOffset
        channels = .allocate(capacity: 16)
        for index in 0..<16 {
            channels[index] = ChannelRef(data: nil, stride: 1, frames: 0)
        }
    }

    deinit {
        channels.deallocate()
    }
}
