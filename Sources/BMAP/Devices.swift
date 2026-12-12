/// The devices the headphones are paired with, most recently used first.
public struct PairedDevices: BMAPValue, Equatable {
    public static let address = Functions.pairedDevices

    public let addresses: [BluetoothAddress]

    /// A byte the headphones use for their own bookkeeping, then six bytes a device.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard !payload.isEmpty, (payload.count - 1) % 6 == 0 else { throw .malformed(Self.address, payload: payload) }
        addresses = stride(from: 1, to: payload.count, by: 6).compactMap {
            BluetoothAddress(payload[$0..<($0 + 6)])
        }
    }
}

/// One paired device, as the headphones describe it.
public struct PairedDevice: BMAPValue, Equatable, Identifiable {
    public static let address = Functions.deviceInfo

    public let bluetoothAddress: BluetoothAddress
    public let name: String
    public let isConnected: Bool
    /// Whether this is the device asking, the one the headphones' answer goes to.
    public let isSelf: Bool

    public var id: BluetoothAddress { bluetoothAddress }

    /// `address (6), state, two bytes of unknown use, name`. In the state,
    /// bit 0 is "connected" and bit 1 "the device asking".
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 9, let address = BluetoothAddress(payload[0..<6]) else {
            throw .malformed(Self.address, payload: payload)
        }
        bluetoothAddress = address
        isConnected = payload[6] & 0x01 != 0
        isSelf = payload[6] & 0x02 != 0
        name = Array(payload[9...]).bmapString
    }

    public static func get(_ address: BluetoothAddress) -> Packet {
        Packet(Self.address, .get, address.bytes)
    }

    /// Asks the headphones to connect to a paired device.
    public static func connect(_ address: BluetoothAddress) -> Packet {
        Packet(Functions.connectDevice, .start, [0x00] + address.bytes)
    }

    /// Asks the headphones to disconnect from a device.
    public static func disconnect(_ address: BluetoothAddress) -> Packet {
        Packet(Functions.disconnectDevice, .start, address.bytes)
    }
}

/// Where the audio the headphones play comes from.
public struct AudioSource: BMAPValue, Equatable {
    public static let address = Functions.audioSource

    public enum Kind: UInt8, Sendable {
        case none = 0
        case bluetooth = 1
        case auxiliary = 2
    }

    public let kind: Kind?
    /// The device playing, for Bluetooth.
    public let device: BluetoothAddress?

    /// `supported sources (2 bytes), kind, then the address for Bluetooth`.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 3 else { throw .malformed(Self.address, payload: payload) }
        kind = Kind(rawValue: payload[2])
        device = payload.count >= 9 ? BluetoothAddress(payload[3..<9]) : nil
    }
}
