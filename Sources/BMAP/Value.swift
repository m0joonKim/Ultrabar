/// A value the headphones report at one function: decoded from the payload of
/// its status packet, whether that answers a get or arrives on its own.
public protocol BMAPValue: Sendable {
    static var address: FunctionAddress { get }
    init(payload: [UInt8]) throws(BMAPError)
}

extension BMAPValue {
    /// The packet that asks for this value.
    public static var get: Packet { Packet(address, .get) }

    /// Decodes `packet` if it reports this value.
    public static func decode(_ packet: Packet) throws(BMAPError) -> Self? {
        guard packet.address == address, packet.op == .status || packet.op == .result else { return nil }
        return try Self(payload: packet.payload)
    }
}

/// A setting that is either on or off, in bit 0 of its first byte.
public protocol OnOffSetting: BMAPValue, Equatable {
    var isOn: Bool { get }
    init(isOn: Bool)
}

extension OnOffSetting {
    public init(payload: [UInt8]) throws(BMAPError) {
        guard let byte = payload.first else { throw .malformed(Self.address, payload: payload) }
        self.init(isOn: byte & 0x01 != 0)
    }

    public static func set(_ isOn: Bool) -> Packet {
        Packet(address, .setGet, [isOn ? 1 : 0])
    }
}

/// A Bluetooth device address, in the byte order the headphones send it.
public struct BluetoothAddress: Hashable, Sendable, CustomStringConvertible {
    public let bytes: [UInt8]

    public init?(_ bytes: some Collection<UInt8>) {
        guard bytes.count == 6 else { return nil }
        self.bytes = Array(bytes)
    }

    /// Parses "AA:BB:CC:DD:EE:FF" or "aa-bb-cc-dd-ee-ff".
    public init?(string: String) {
        let parts = string.split(whereSeparator: { $0 == ":" || $0 == "-" })
        let bytes = parts.compactMap { UInt8($0, radix: 16) }
        guard parts.count == 6, bytes.count == 6 else { return nil }
        self.bytes = bytes
    }

    public var description: String {
        bytes.map { $0.hex.uppercased() }.joined(separator: ":")
    }
}

extension [UInt8] {
    /// Text the headphones send: UTF-8, padded with zero bytes.
    var bmapString: String {
        let end = firstIndex(of: 0) ?? endIndex
        return String(decoding: self[startIndex..<end], as: UTF8.self)
    }
}

extension UInt8 {
    /// Two lowercase hex digits.
    public var hex: String {
        let digits = String(self, radix: 16)
        return digits.count == 1 ? "0" + digits : digits
    }
}
