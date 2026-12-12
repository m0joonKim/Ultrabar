import Foundation
import IOBluetooth

/// The headphones' BMAP channel over Bluetooth Classic RFCOMM.
///
/// Opening follows the sequence bosectl found to work on macOS: read the
/// service records, open the link, then open the channel synchronously.
@MainActor
public final class RFCOMMTransport: BMAPTransport {
    /// The QuietComfort Ultra models carry BMAP on channel 2.
    public static let defaultChannel: BluetoothRFCOMMChannelID = 2

    public var onReceive: (@MainActor ([UInt8]) -> Void)?
    public var onClose: (@MainActor () -> Void)?

    public let address: String
    private let channelID: BluetoothRFCOMMChannelID
    private let delegate = ChannelDelegate()
    private var channel: IOBluetoothRFCOMMChannel?

    public var isOpen: Bool { channel?.isOpen() ?? false }

    public init(address: String, channel: BluetoothRFCOMMChannelID = defaultChannel) {
        self.address = address
        self.channelID = channel
        delegate.onData = { [weak self] bytes in self?.onReceive?(bytes) }
        delegate.onClosed = { [weak self] in self?.channelDidClose() }
    }

    /// Callers check first that the headphones are connected to this Mac
    /// (see `Discovery`), so that opening never pulls them from another device.
    public func open() async throws {
        guard !isOpen else { return }
        guard let device = IOBluetoothDevice(addressString: address) else {
            throw TransportError.deviceNotFound(address)
        }
        Log.transport.info("Opening \(self.address, privacy: .private) channel \(self.channelID)")
        if device.performSDPQuery(delegate) == kIOReturnSuccess {
            _ = try? await delegate.sdpDone.wait(upTo: .seconds(5), timeoutError: TransportError.timedOut("Reading services"))
        }
        try await openLink(to: device)
        // Opened straight after the link, the channel is refused.
        try await Task.sleep(for: .milliseconds(300))
        do {
            channel = try await openChannel(on: device)
            Log.transport.info("Channel open")
        } catch {
            Log.transport.error("Channel open failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    public func write(_ bytes: [UInt8]) throws {
        guard let channel, channel.isOpen() else { throw TransportError.closed }
        var buffer = bytes
        let status = buffer.withUnsafeMutableBytes { raw in
            channel.writeSync(raw.baseAddress, length: UInt16(raw.count))
        }
        guard status == kIOReturnSuccess else { throw TransportError.failed("Writing", status: status) }
    }

    public func close() {
        guard let channel else { return }
        self.channel = nil
        channel.close()
    }

    /// Opens the link even when it's already up: that gives this process a
    /// handle on it, without which the channel open fails.
    private func openLink(to device: IOBluetoothDevice) async throws {
        let status = device.openConnection(delegate)
        guard status == kIOReturnSuccess else { throw TransportError.failed("Connecting", status: status) }
        // IOBluetooth doesn't call back when the link already exists, so
        // watch the state instead.
        let deadline = ContinuousClock.now + .seconds(8)
        while !device.isConnected() {
            guard ContinuousClock.now < deadline else { throw TransportError.timedOut("Connecting") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    /// The synchronous open spins the run loop until the headphones answer.
    /// It has to run from a run loop block: called from a Swift task, which
    /// runs on the main dispatch queue, it fails. The block runs in the common
    /// modes so that it also runs while a menu or panel is open. The
    /// asynchronous open never reports completion for these headphones.
    private func openChannel(on device: IOBluetoothDevice) async throws -> IOBluetoothRFCOMMChannel {
        let channelID = channelID
        let delegate = delegate
        nonisolated(unsafe) let device = device
        return try await withCheckedThrowingContinuation { continuation in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated {
                    var channel: IOBluetoothRFCOMMChannel?
                    let status = device.openRFCOMMChannelSync(&channel, withChannelID: channelID, delegate: delegate)
                    if status == kIOReturnSuccess, let channel, channel.isOpen() {
                        nonisolated(unsafe) let opened = channel
                        continuation.resume(returning: opened)
                    } else {
                        channel?.close()
                        continuation.resume(throwing: TransportError.failed("Opening channel \(channelID)", status: status))
                    }
                }
            }
        }
    }

    /// Reports a close the other side or the link made; one `close()`
    /// made has already cleared `channel`, and its caller knows.
    private func channelDidClose() {
        guard channel != nil else { return }
        channel = nil
        onClose?()
    }
}

/// Receives IOBluetooth's callbacks, which arrive on the main run loop.
@MainActor
private final class ChannelDelegate: NSObject, IOBluetoothRFCOMMChannelDelegate {
    let sdpDone = Waiter<IOReturn>()
    var onData: (@MainActor ([UInt8]) -> Void)?
    var onClosed: (@MainActor () -> Void)?

    @objc nonisolated func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        onMainActor { [weak self] in self?.sdpDone.resume(returning: status) }
    }

    @objc nonisolated func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {}

    nonisolated func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        guard let data, length > 0 else { return }
        let bytes = Array(UnsafeRawBufferPointer(start: data, count: length))
        onMainActor { [weak self] in self?.onData?(bytes) }
    }

    nonisolated func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
        onMainActor { [weak self] in self?.onClosed?() }
    }
}
