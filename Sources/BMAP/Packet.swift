/// A function of the headphones: a function block, and a function within it.
///
/// BMAP groups related functions into blocks, such as block 1 for settings and
/// block 31 for audio modes. `[1.7]` is the equalizer in the settings block.
public struct FunctionAddress: Hashable, Sendable, CustomStringConvertible {
    public let block: UInt8
    public let function: UInt8

    public init(_ block: UInt8, _ function: UInt8) {
        self.block = block
        self.function = function
    }

    public var description: String { "[\(block).\(function)]" }
}

/// What a packet asks for or reports. The low four bits of a packet's third
/// byte carry it.
public enum Operator: UInt8, Sendable, CaseIterable {
    case set = 0
    case get = 1
    /// Writes a value and reads it back.
    case setGet = 2
    /// The headphones' answer to a get, or a change they report on their own.
    case status = 3
    case error = 4
    /// Starts an action, like switching modes.
    case start = 5
    /// An action has finished.
    case result = 6
    /// An action is under way; its result follows.
    case processing = 7

    /// Whether the headphones send this, as opposed to a client.
    public var isReply: Bool {
        switch self {
        case .status, .error, .result, .processing: true
        case .set, .get, .setGet, .start: false
        }
    }
}

/// One BMAP message:
///
/// ```text
/// block | function | flags (low 4 bits: operator) | payload length | payload
/// ```
public struct Packet: Equatable, Sendable, CustomStringConvertible {
    public static let headerSize = 4
    public static let maxPayloadSize = Int(UInt8.max)

    public var address: FunctionAddress
    public var op: Operator
    public var payload: [UInt8]

    public init(_ address: FunctionAddress, _ op: Operator, _ payload: [UInt8] = []) {
        self.address = address
        self.op = op
        self.payload = payload
    }

    public func encoded() throws(BMAPError) -> [UInt8] {
        guard payload.count <= Self.maxPayloadSize else { throw .payloadTooLong(address, payload.count) }
        return [address.block, address.function, op.rawValue, UInt8(payload.count)] + payload
    }

    public var description: String {
        let bytes = payload.map(\.hex).joined(separator: " ")
        return "\(address) \(op) [\(bytes)]"
    }
}
