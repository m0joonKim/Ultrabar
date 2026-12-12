/// A byte stream to the headphones' BMAP channel.
///
/// Everything happens on the main actor: IOBluetooth delivers its callbacks
/// on the main run loop.
@MainActor
public protocol BMAPTransport: AnyObject {
    /// Called with bytes as they arrive.
    var onReceive: (@MainActor ([UInt8]) -> Void)? { get set }
    /// Called once when the channel closes, on either side.
    var onClose: (@MainActor () -> Void)? { get set }
    var isOpen: Bool { get }

    func open() async throws
    func write(_ bytes: [UInt8]) throws
    func close()
}

public enum TransportError: Error, Equatable, Sendable, CustomStringConvertible {
    case deviceNotFound(String)
    /// IOBluetooth refused, with its `IOReturn` status.
    case failed(String, status: Int32)
    case timedOut(String)
    case closed

    public var description: String {
        switch self {
        case let .deviceNotFound(address): "No paired device has the address \(address)"
        case let .failed(step, status): "\(step) failed (IOReturn 0x\(String(UInt32(bitPattern: status), radix: 16)))"
        case let .timedOut(step): "\(step) took too long"
        case .closed: "The connection to the headphones closed"
        }
    }
}
