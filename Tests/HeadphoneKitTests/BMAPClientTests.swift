import BMAP
import Testing
@testable import HeadphoneKit

/// Plays the headphones' side: answers each written packet from a script.
@MainActor
final class FakeTransport: BMAPTransport {
    var onReceive: (@MainActor ([UInt8]) -> Void)?
    var onClose: (@MainActor () -> Void)?
    private(set) var isOpen = false
    private(set) var written: [Packet] = []
    /// Bytes to send back for a request, by its address.
    var replies: [FunctionAddress: [UInt8]] = [:]

    func open() async throws { isOpen = true }

    func write(_ bytes: [UInt8]) throws {
        guard isOpen else { throw TransportError.closed }
        var decoder = PacketDecoder()
        let packets = decoder.feed(bytes)
        written += packets
        for packet in packets {
            if let reply = replies[packet.address] {
                Task { @MainActor in self.onReceive?(reply) }
            }
        }
    }

    func close() { isOpen = false }

    /// Sends bytes as if the headphones reported something on their own.
    func push(_ bytes: [UInt8]) { onReceive?(bytes) }

    func dropConnection() {
        isOpen = false
        onClose?()
    }
}

@MainActor
@Suite struct BMAPClientTests {
    @Test func returnsTheAnswerToARequest() async throws {
        let transport = FakeTransport()
        transport.replies[Functions.battery] = [0x02, 0x02, 0x03, 0x04, 0x3c, 0xff, 0xff, 0x00]
        let client = BMAPClient(transport: transport)
        try await client.connect()

        let answer = try await client.send(BatteryLevel.get)
        #expect(try BatteryLevel(payload: answer.payload).percent == 60)
    }

    @Test func throwsWhenTheHeadphonesRefuse() async throws {
        let transport = FakeTransport()
        transport.replies[Functions.noiseCancelling] = [0x01, 0x05, 0x04, 0x01, 0x05]
        let client = BMAPClient(transport: transport)
        try await client.connect()

        await #expect(throws: BMAPError.device(Functions.noiseCancelling, code: 5)) {
            try await client.send(Packet(Functions.noiseCancelling, .setGet, [3, 1]))
        }
    }

    @Test func waitsPastProcessingForTheResult() async throws {
        let transport = FakeTransport()
        // Under way, then done.
        transport.replies[Functions.currentMode] = [0x1f, 0x03, 0x07, 0x00, 0x1f, 0x03, 0x06, 0x01, 0x01]
        let client = BMAPClient(transport: transport)
        try await client.connect()

        let answer = try await client.send(CurrentMode.select(1))
        #expect(answer.op == .result)
    }

    @Test func sendsTheNextRequestOnlyOnceTheLastIsAnswered() async throws {
        let transport = FakeTransport()
        transport.replies[Functions.currentMode] = [0x1f, 0x03, 0x03, 0x01, 0x00]
        let client = BMAPClient(transport: transport)
        try await client.connect()

        let battery = Task { try await client.send(BatteryLevel.get) }
        let mode = Task { try await client.send(CurrentMode.get) }
        for _ in 0..<10 { await Task.yield() }
        #expect(transport.written.map(\.address) == [Functions.battery])

        transport.push([0x02, 0x02, 0x03, 0x01, 0x3c])
        #expect(try await battery.value.address == Functions.battery)
        #expect(try await mode.value.address == Functions.currentMode)
        #expect(transport.written.map(\.address) == [Functions.battery, Functions.currentMode])
    }

    @Test func publishesChangesTheHeadphonesReportOnTheirOwn() async throws {
        let transport = FakeTransport()
        let client = BMAPClient(transport: transport)
        try await client.connect()

        transport.push([0x1f, 0x03, 0x03, 0x01, 0x02])
        var updates = client.updates.makeAsyncIterator()
        let update = await updates.next()
        #expect(try update.flatMap(CurrentMode.decode)?.index == 2)
    }

    @Test func failsTheRequestInFlightWhenTheConnectionDrops() async throws {
        let transport = FakeTransport()
        let client = BMAPClient(transport: transport)
        try await client.connect()
        var disconnected = false
        client.onDisconnect = { disconnected = true }

        let request = Task { try await client.send(BatteryLevel.get) }
        for _ in 0..<10 { await Task.yield() }
        transport.dropConnection()
        await #expect(throws: TransportError.closed) { try await request.value }
        #expect(disconnected)

        // Later requests fail at once.
        await #expect(throws: TransportError.closed) { try await client.send(BatteryLevel.get) }
    }

    @Test func timesOutWithoutAnAnswer() async throws {
        let client = BMAPClient(transport: FakeTransport())
        try await client.connect()
        await #expect(throws: TransportError.self) {
            try await client.send(BatteryLevel.get, timeout: .milliseconds(50))
        }
    }
}
