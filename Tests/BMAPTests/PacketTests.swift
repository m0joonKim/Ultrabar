import Testing
@testable import BMAP

@Suite struct PacketTests {
    @Test func encodesHeaderAndPayload() throws {
        #expect(try BatteryLevel.get.encoded() == [0x02, 0x02, 0x01, 0x00])
        #expect(try CurrentMode.select(1).encoded() == [0x1f, 0x03, 0x05, 0x02, 0x01, 0x00])
    }

    @Test func refusesPayloadsLongerThanALengthByte() {
        let packet = Packet(Functions.productName, .setGet, Array(repeating: 0x41, count: 256))
        #expect(throws: BMAPError.payloadTooLong(Functions.productName, 256)) { try packet.encoded() }
    }

    @Test func decodesPacketsThatArriveTogether() {
        var decoder = PacketDecoder()
        let packets = decoder.feed([0x02, 0x02, 0x03, 0x01, 0x3c, 0x1f, 0x03, 0x03, 0x01, 0x00])
        #expect(packets == [
            Packet(Functions.battery, .status, [0x3c]),
            Packet(Functions.currentMode, .status, [0x00]),
        ])
    }

    @Test func waitsForTheRestOfASplitPacket() {
        var decoder = PacketDecoder()
        #expect(decoder.feed([0x02, 0x02, 0x03]).isEmpty)
        #expect(decoder.feed([0x04, 0x3c, 0xff]).isEmpty)
        #expect(decoder.feed([0xff, 0x00]) == [Packet(Functions.battery, .status, [0x3c, 0xff, 0xff, 0x00])])
    }

    @Test func skipsPacketsWithUnknownOperators() {
        var decoder = PacketDecoder()
        let packets = decoder.feed([0x01, 0x06, 0x0f, 0x01, 0x00, 0x02, 0x02, 0x03, 0x01, 0x50])
        #expect(packets == [Packet(Functions.battery, .status, [0x50])])
    }

    @Test func readsTheOperatorFromTheLowFourBits() {
        var decoder = PacketDecoder()
        #expect(decoder.feed([0x02, 0x02, 0x13, 0x01, 0x50]).first?.op == .status)
    }

    @Test func decodesOnlyPacketsForItsOwnFunction() throws {
        #expect(try BatteryLevel.decode(Packet(Functions.currentMode, .status, [1])) == nil)
        #expect(try BatteryLevel.decode(Packet(Functions.battery, .get)) == nil)
        #expect(try BatteryLevel.decode(Packet(Functions.battery, .status, [80]))?.percent == 80)
    }
}
