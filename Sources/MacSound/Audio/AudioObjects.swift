import AudioToolbox
import CoreAudio
import Foundation

enum AudioObjects {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static func has(
        _ objectID: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> Bool {
        var address = address(selector, scope: scope, element: element)
        return AudioObjectHasProperty(objectID, &address)
    }

    static func get<T>(
        _ objectID: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain,
        default value: T
    ) -> T? {
        var address = address(selector, scope: scope, element: element)
        var size = UInt32(MemoryLayout<T>.size)
        var data = value
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &data)
        return status == noErr ? data : nil
    }

    static func set<T>(
        _ objectID: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain,
        value: T
    ) -> OSStatus {
        var address = address(selector, scope: scope, element: element)
        var data = value
        let size = UInt32(MemoryLayout<T>.size)
        return AudioObjectSetPropertyData(objectID, &address, 0, nil, size, &data)
    }

    static func copyString(
        _ objectID: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> String? {
        var address = address(selector, scope: scope)
        var unmanaged: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &unmanaged) { pointer in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, pointer)
        }
        guard status == noErr, let unmanaged else { return nil }
        return unmanaged.takeRetainedValue() as String
    }

    static func objectIDs(
        _ objectID: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var address = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size) == noErr, size > 0 else {
            return []
        }
        let count = Int(size) / MemoryLayout<AudioObjectID>.stride
        var values = [AudioObjectID](repeating: 0, count: count)
        let status = values.withUnsafeMutableBytes { raw in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, raw.baseAddress!)
        }
        return status == noErr ? values : []
    }

    static func describe(_ status: OSStatus) -> String {
        let bytes: [UInt8] = [
            UInt8((status >> 24) & 0xff),
            UInt8((status >> 16) & 0xff),
            UInt8((status >> 8) & 0xff),
            UInt8(status & 0xff),
        ]
        if bytes.allSatisfy({ $0 >= 32 && $0 < 127 }) {
            let code = String(bytes: bytes, encoding: .ascii) ?? "\(status)"
            return "\(code) (\(status))"
        }
        return "\(status)"
    }
}

struct OutputDevice {
    var id: AudioDeviceID
    var uid: String
    var name: String

    static func current() -> OutputDevice? {
        guard let id: AudioDeviceID = AudioObjects.get(
            AudioObjects.system,
            kAudioHardwarePropertyDefaultOutputDevice,
            default: 0
        ), id != 0 else { return nil }
        let uid = AudioObjects.copyString(id, kAudioDevicePropertyDeviceUID) ?? ""
        let name = AudioObjects.copyString(id, kAudioObjectPropertyName) ?? "Output"
        guard !uid.isEmpty else { return nil }
        return OutputDevice(id: id, uid: uid, name: name)
    }

    func inputStreamCount() -> Int {
        AudioObjects.objectIDs(id, kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeInput).count
    }

    func volume() -> Float? {
        if let value = scalar(kAudioHardwareServiceDeviceProperty_VirtualMainVolume) {
            return value
        }
        if let value = scalar(kAudioDevicePropertyVolumeScalar) {
            return value
        }
        let left = scalar(kAudioDevicePropertyVolumeScalar, element: 1)
        let right = scalar(kAudioDevicePropertyVolumeScalar, element: 2)
        switch (left, right) {
        case let (left?, right?):
            return (left + right) / 2
        case let (left?, nil):
            return left
        case let (nil, right?):
            return right
        default:
            return nil
        }
    }

    func setVolume(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        if AudioObjects.has(id, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput) {
            _ = AudioObjects.set(
                id,
                kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                scope: kAudioDevicePropertyScopeOutput,
                value: clamped
            )
            return
        }
        _ = AudioObjects.set(id, kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, value: clamped)
        _ = AudioObjects.set(id, kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: 1, value: clamped)
        _ = AudioObjects.set(id, kAudioDevicePropertyVolumeScalar, scope: kAudioDevicePropertyScopeOutput, element: 2, value: clamped)
    }

    func isMuted() -> Bool {
        guard let flag: UInt32 = AudioObjects.get(
            id,
            kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeOutput,
            default: 0
        ) else { return false }
        return flag != 0
    }

    func setMuted(_ muted: Bool) {
        guard AudioObjects.has(id, kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput) else { return }
        _ = AudioObjects.set(
            id,
            kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeOutput,
            value: muted ? UInt32(1) : UInt32(0)
        )
    }

    private func scalar(
        _ selector: AudioObjectPropertySelector,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> Float? {
        guard AudioObjects.has(id, selector, scope: kAudioDevicePropertyScopeOutput, element: element) else { return nil }
        return AudioObjects.get(id, selector, scope: kAudioDevicePropertyScopeOutput, element: element, default: Float(0))
    }
}
