import BMAP

/// Sends requests to the headphones one at a time and matches each with its
/// answer.
///
/// Every value the headphones report, whether it answers a request or comes
/// on its own (like a mode changed with the button), is also published on
/// `updates`, so a model can stay in sync from that one stream.
@MainActor
public final class BMAPClient {
    public let updates: AsyncStream<Packet>
    /// Called when the connection drops.
    public var onDisconnect: (@MainActor () -> Void)?

    private let transport: any BMAPTransport
    private let updatesContinuation: AsyncStream<Packet>.Continuation
    private var decoder = PacketDecoder()
    private var inFlight: (address: FunctionAddress, reply: Waiter<Packet>)?
    private var queueTail: Task<Void, Never>?

    public var isConnected: Bool { transport.isOpen }

    public init(transport: any BMAPTransport) {
        self.transport = transport
        (updates, updatesContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(64))
        transport.onReceive = { [weak self] bytes in self?.receive(bytes) }
        transport.onClose = { [weak self] in self?.transportDidClose() }
    }

    public func connect() async throws {
        decoder.reset()
        try await transport.open()
    }

    public func disconnect() {
        transport.close()
        transportDidClose()
    }

    /// Sends `packet` once the requests before it are answered, and returns
    /// its answer. Throws `BMAPError.device` when the headphones refuse it.
    @discardableResult
    public func send(_ packet: Packet, timeout: Duration = .seconds(3)) async throws -> Packet {
        let previous = queueTail
        let request = Task { @MainActor in
            await previous?.value
            return try await self.perform(packet, timeout: timeout)
        }
        queueTail = Task { _ = try? await request.value }
        return try await request.value
    }

    private func perform(_ packet: Packet, timeout: Duration) async throws -> Packet {
        let reply = Waiter<Packet>()
        inFlight = (packet.address, reply)
        defer { inFlight = nil }
        try transport.write(packet.encoded())
        let answer = try await reply.wait(upTo: timeout, timeoutError: TransportError.timedOut("Waiting for \(packet.address)"))
        if answer.op == .error {
            throw BMAPError.device(answer.address, code: answer.payload.first ?? 0)
        }
        return answer
    }

    private func receive(_ bytes: [UInt8]) {
        for packet in decoder.feed(bytes) {
            if let inFlight, inFlight.address == packet.address, packet.op.isReply,
               packet.op != .processing // An action under way: its result follows.
            {
                inFlight.reply.resume(returning: packet)
            }
            if packet.op == .status || packet.op == .result {
                updatesContinuation.yield(packet)
            }
        }
    }

    private func transportDidClose() {
        inFlight?.reply.resume(throwing: TransportError.closed)
        decoder.reset()
        onDisconnect?()
    }
}
