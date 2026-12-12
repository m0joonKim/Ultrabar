/// The reasons the headphones give for refusing a request.
public enum DeviceErrorCode: UInt8, Sendable {
    case unknown = 0
    case length = 1
    case checksum = 2
    case blockNotSupported = 3
    case functionNotSupported = 4
    /// The operator isn't allowed, often because it needs authentication.
    case operatorNotSupported = 5
    case invalidData = 6
    case dataUnavailable = 7
    /// A temporary failure, or a value the firmware won't take.
    case runtime = 8
    case timeout = 9
    case invalidState = 10
    case insecureTransport = 20
}

public enum BMAPError: Error, Equatable, Sendable {
    /// The headphones answered with an error packet.
    case device(FunctionAddress, code: UInt8)
    /// An answer whose payload doesn't have the expected layout.
    case malformed(FunctionAddress, payload: [UInt8])
    case payloadTooLong(FunctionAddress, Int)
    case invalidArgument(String)

    /// The named error code, when it's one BMAP defines.
    public var deviceErrorCode: DeviceErrorCode? {
        guard case let .device(_, code) = self else { return nil }
        return DeviceErrorCode(rawValue: code)
    }
}

extension BMAPError: CustomStringConvertible {
    public var description: String {
        switch self {
        case let .device(address, code):
            let name = DeviceErrorCode(rawValue: code).map { "\($0)" } ?? "code \(code)"
            return "The headphones refused \(address): \(name)"
        case let .malformed(address, payload):
            return "Unexpected answer from \(address): \(payload.count) bytes"
        case let .payloadTooLong(address, count):
            return "Payload for \(address) is \(count) bytes; at most 255 fit"
        case let .invalidArgument(message):
            return message
        }
    }
}
