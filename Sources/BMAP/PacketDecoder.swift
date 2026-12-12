/// Splits the bytes read from the headphones into packets.
///
/// One read can hold several packets, and one packet can be split across
/// reads, so incomplete bytes wait for the next `feed`.
public struct PacketDecoder: Sendable {
    private var buffer: [UInt8] = []

    public init() {}

    public mutating func feed(_ bytes: some Sequence<UInt8>) -> [Packet] {
        buffer.append(contentsOf: bytes)
        var packets: [Packet] = []
        var start = 0
        while buffer.count - start >= Packet.headerSize {
            let end = start + Packet.headerSize + Int(buffer[start + 3])
            guard end <= buffer.count else { break }
            // Packets with an operator this library doesn't know are skipped whole.
            if let op = Operator(rawValue: buffer[start + 2] & 0x0f) {
                let address = FunctionAddress(buffer[start], buffer[start + 1])
                packets.append(Packet(address, op, Array(buffer[(start + Packet.headerSize)..<end])))
            }
            start = end
        }
        buffer.removeFirst(start)
        return packets
    }

    public mutating func reset() {
        buffer.removeAll()
    }
}
