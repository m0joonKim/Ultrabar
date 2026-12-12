import AudioToolbox
import CoreAudio
import Foundation

/// The volume of the Mac's current output, the one the volume keys change.
public enum SystemVolume {
    /// From 0 to 1, or nil when the output has no adjustable volume.
    public static var level: Float? {
        guard let device = currentDevice else { return nil }
        return device.value(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
    }

    public static func setLevel(_ level: Float) {
        guard let device = currentDevice else { return }
        let clamped = min(max(level, 0), 1)
        device.set(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput, to: clamped)
        // Turning the volume up unmutes, as the volume keys do.
        if clamped > 0, isMuted { setMuted(false) }
    }

    public static var isMuted: Bool {
        guard let device = currentDevice, let muted: UInt32 = device.value(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput) else {
            return false
        }
        return muted != 0
    }

    public static func setMuted(_ muted: Bool) {
        currentDevice?.set(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, to: UInt32(muted ? 1 : 0))
    }

    private static var currentDevice: AudioObject? {
        let id: AudioObjectID? = AudioObject.system.value(kAudioHardwarePropertyDefaultOutputDevice)
        return id.map(AudioObject.init)
    }
}

/// Calls back on the main queue when the output device, its volume or its
/// mute state changes, such as with the volume keys.
public final class SystemVolumeObserver: @unchecked Sendable {
    private let onChange: @Sendable () -> Void
    private var observedDevice: AudioObjectID?
    private let lock = NSLock()
    private lazy var deviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.observeCurrentDevice()
        self?.onChange()
    }
    private lazy var valueListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.onChange()
    }

    private static let valueSelectors = [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]

    public init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        var address = AudioObject.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, deviceListener)
        observeCurrentDevice()
    }

    deinit {
        var address = AudioObject.address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, deviceListener)
        stopObservingDevice()
    }

    private func observeCurrentDevice() {
        lock.lock()
        defer { lock.unlock() }
        stopObservingDeviceLocked()
        guard let id: AudioObjectID = AudioObject.system.value(kAudioHardwarePropertyDefaultOutputDevice) else { return }
        for selector in Self.valueSelectors {
            var address = AudioObject.address(selector, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(id, &address, .main, valueListener)
        }
        observedDevice = id
    }

    private func stopObservingDevice() {
        lock.lock()
        defer { lock.unlock() }
        stopObservingDeviceLocked()
    }

    private func stopObservingDeviceLocked() {
        guard let id = observedDevice else { return }
        for selector in Self.valueSelectors {
            var address = AudioObject.address(selector, kAudioObjectPropertyScopeOutput, kAudioObjectPropertyElementMain)
            AudioObjectRemovePropertyListenerBlock(id, &address, .main, valueListener)
        }
        observedDevice = nil
    }
}

/// Calls back on the main queue when an audio device appears or goes away,
/// such as when Bluetooth headphones connect.
///
/// This stands in for IOBluetooth's connect notifications: while a process
/// is registered for those, opening an RFCOMM channel fails.
public final class AudioDeviceListObserver: @unchecked Sendable {
    private let listener: AudioObjectPropertyListenerBlock

    public init(onChange: @escaping @Sendable () -> Void) {
        listener = { _, _ in onChange() }
        var address = AudioObject.address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
    }

    deinit {
        var address = AudioObject.address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain)
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
    }
}
