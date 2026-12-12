/// Which product the headphones are, by Bose's product ID.
public struct ProductIdentity: BMAPValue, Equatable {
    public static let address = Functions.productID

    public let productID: UInt16
    public let variant: UInt8

    public init(productID: UInt16, variant: UInt8) {
        self.productID = productID
        self.variant = variant
    }

    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 3 else { throw .malformed(Self.address, payload: payload) }
        self.init(productID: UInt16(payload[0]) << 8 | UInt16(payload[1]), variant: payload[2])
    }
}

/// The firmware version, such as "1.6.7+g6ebabd2".
public struct FirmwareVersion: BMAPValue, Equatable {
    public static let address = Functions.firmwareVersion

    public let raw: String

    public init(payload: [UInt8]) throws(BMAPError) {
        raw = payload.bmapString
    }

    /// The version without its build suffix, such as "1.6.7".
    public var version: String {
        String(raw.prefix { $0 != "+" })
    }
}

/// The battery charge, in percent.
public struct BatteryLevel: BMAPValue, Equatable {
    public static let address = Functions.battery

    public let percent: Int

    public init(percent: Int) {
        self.percent = percent
    }

    /// The first byte is the level; headphones send `level ff ff 00`.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard let level = payload.first, level <= 100 else { throw .malformed(Self.address, payload: payload) }
        percent = Int(level)
    }
}

/// The name the headphones show to other devices.
public struct ProductName: BMAPValue, Equatable {
    public static let address = Functions.productName
    /// Names longer than this, in UTF-8 bytes, are refused.
    public static let maxLength = 30

    public let name: String

    /// A flag byte comes first, then the name.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard !payload.isEmpty else { throw .malformed(Self.address, payload: payload) }
        name = Array(payload.dropFirst()).bmapString
    }

    public static func set(_ name: String) throws(BMAPError) -> Packet {
        let bytes = Array(name.utf8)
        guard !bytes.isEmpty, bytes.count <= maxLength else {
            throw .invalidArgument("A name must be 1 to \(maxLength) bytes long")
        }
        return Packet(address, .setGet, bytes)
    }
}

/// Asks the headphones to report changes in some function blocks without
/// being asked. They report what they change themselves, such as the battery
/// level, but not what another device, such as Bose's phone app, changes.
public enum Notifications {
    /// `1`, then a big-endian bitmap of blocks: 0, 1, 2, 4, 5, 9, 16, 18 and
    /// 31. The first generation of QC Ultra keeps 0, 1, 2, 4, 5, 9, 18 and 31.
    public static let request = Packet(Functions.notifications, .setGet, [0x01, 0x80, 0x05, 0x02, 0x37])
}
