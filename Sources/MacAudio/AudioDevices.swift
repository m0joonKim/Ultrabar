import CoreAudio
import Foundation

/// An audio output device of this Mac.
public struct OutputDevice: Equatable, Sendable, Identifiable {
    public let id: AudioObjectID
    public let name: String
    public let uid: String
    public let isBluetooth: Bool
    public let kind: Kind

    /// How the device is attached, for the picture that stands for it.
    public enum Kind: Sendable {
        case builtIn, bluetooth, display, airPlay, usb, other
    }

    /// For Bluetooth devices, the address CoreAudio puts in the UID, as
    /// "AA:BB:CC:DD:EE:FF".
    public var bluetoothAddress: String? {
        guard isBluetooth else { return nil }
        let prefix = uid.prefix { $0 != ":" }
        guard prefix.count == 17 else { return nil }
        return prefix.replacingOccurrences(of: "-", with: ":").uppercased()
    }
}

public enum AudioDevices {
    /// The devices that can play sound.
    public static func outputs() -> [OutputDevice] {
        let ids: [AudioObjectID] = AudioObject.system.array(kAudioHardwarePropertyDevices) ?? []
        return ids.compactMap { id in
            let device = AudioObject(id)
            guard device.hasOutputStreams else { return nil }
            let transport: UInt32 = device.value(kAudioDevicePropertyTransportType) ?? 0
            return OutputDevice(
                id: id,
                name: device.string(kAudioObjectPropertyName) ?? "",
                uid: device.string(kAudioDevicePropertyDeviceUID) ?? "",
                isBluetooth: transport == kAudioDeviceTransportTypeBluetooth,
                kind: kind(of: transport)
            )
        }
    }

    /// The devices sound can be sent to, as the Sound settings list them:
    /// not those hidden or that can't be the Mac's output.
    public static func choosableOutputs() -> [OutputDevice] {
        outputs().filter { output in
            let device = AudioObject(output.id)
            let isHidden: UInt32 = device.value(kAudioDevicePropertyIsHidden) ?? 0
            let canBeDefault: UInt32 = device.value(kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: kAudioObjectPropertyScopeOutput) ?? 1
            return isHidden == 0 && canBeDefault != 0
        }
    }

    /// Sends the Mac's sound to a device.
    @discardableResult
    public static func setDefaultOutput(_ device: OutputDevice) -> Bool {
        AudioObject.system.set(kAudioHardwarePropertyDefaultOutputDevice, to: device.id)
    }

    private static func kind(of transport: UInt32) -> OutputDevice.Kind {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: .display
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        case kAudioDeviceTransportTypeUSB: .usb
        default: .other
        }
    }

    public static func defaultOutput() -> OutputDevice? {
        guard let id: AudioObjectID = AudioObject.system.value(kAudioHardwarePropertyDefaultOutputDevice) else {
            return nil
        }
        return outputs().first { $0.id == id }
    }
}
