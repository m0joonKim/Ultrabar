import CoreAudio
import Foundation

/// A thin wrapper over CoreAudio's property API.
struct AudioObject {
    static let system = AudioObject(AudioObjectID(kAudioObjectSystemObject))

    let id: AudioObjectID

    init(_ id: AudioObjectID) {
        self.id = id
    }

    func value<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, element: UInt32 = kAudioObjectPropertyElementMain) -> T? {
        var address = Self.address(selector, scope, element)
        var size = UInt32(MemoryLayout<T>.size)
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return pointer.pointee
    }

    @discardableResult
    func set<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, element: UInt32 = kAudioObjectPropertyElementMain, to value: T) -> Bool {
        var address = Self.address(selector, scope, element)
        var value = value
        return AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    func array<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [T]? {
        var address = Self.address(selector, scope, kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr else { return nil }
        let count = Int(size) / MemoryLayout<T>.stride
        let pointer = UnsafeMutablePointer<T>.allocate(capacity: max(count, 1))
        defer { pointer.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer) == noErr else { return nil }
        return Array(UnsafeBufferPointer(start: pointer, count: count))
    }

    func string(_ selector: AudioObjectPropertySelector) -> String? {
        let value: Unmanaged<CFString>? = value(selector)
        return value?.takeRetainedValue() as String?
    }

    var hasOutputStreams: Bool {
        var address = Self.address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ element: UInt32) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }
}
