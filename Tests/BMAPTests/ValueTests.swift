import Testing
@testable import BMAP

/// Payloads a QuietComfort Ultra Headphones (0x4066, firmware 1.6.7) sent,
/// with addresses and names replaced.
@Suite struct ValueTests {
    @Test func productIdentity() throws {
        let identity = try ProductIdentity(payload: [0x40, 0x66, 0x01])
        #expect(identity.productID == 0x4066)
        #expect(identity.variant == 1)
    }

    @Test func firmwareVersionWithoutBuildSuffix() throws {
        let firmware = try FirmwareVersion(payload: Array("1.6.7+g6ebabd2".utf8))
        #expect(firmware.version == "1.6.7")
    }

    @Test func battery() throws {
        #expect(try BatteryLevel(payload: [0x3c, 0xff, 0xff, 0x00]).percent == 60)
        #expect(throws: BMAPError.self) { try BatteryLevel(payload: []) }
    }

    @Test func productNameSkipsTheFlagByte() throws {
        #expect(try ProductName(payload: [0x00] + Array("My Ultras".utf8)).name == "My Ultras")
        #expect(try ProductName.set("Desk").payload == Array("Desk".utf8))
        #expect(throws: BMAPError.self) { try ProductName.set("") }
    }

    @Test func equalizer() throws {
        let eq = try Equalizer(payload: [0xf6, 0x0a, 0x08, 0x00, 0xf6, 0x0a, 0x00, 0x01, 0xf6, 0x0a, 0xf7, 0x02])
        #expect(eq == Equalizer(bass: 8, mid: 0, treble: -9))
        #expect(try Equalizer.set(.treble, to: -3).payload == [0xfd, 0x02])
        #expect(throws: BMAPError.self) { try Equalizer.set(.bass, to: 11) }
        #expect(Equalizer.Preset(rawValue: "bass-reducer")?.equalizer == Equalizer(bass: -8, mid: -2, treble: 0))
        #expect(Equalizer(bass: -8, mid: -2, treble: 0).preset == .bassReducer)
        #expect(eq.preset == nil)
    }

    @Test func voicePromptsKeepTheLanguage() throws {
        let prompts = try VoicePrompts(payload: [0xe1, 0x00, 0x01, 0x81, 0x5e, 0x01, 0x01])
        #expect(prompts.isOn)
        #expect(prompts.language == 1)
        #expect(prompts.setting(isOn: false).payload == [0x01])
        #expect(prompts.setting(isOn: true).payload == [0x21])
    }

    @Test func sidetone() throws {
        #expect(try Sidetone(payload: [0x01, 0x02, 0x0f]).level == .medium)
        #expect(Sidetone.set(.off).payload == [0x01, 0x00])
    }

    @Test func onOffSettings() throws {
        #expect(try Multipoint(payload: [0x07]).isOn)
        #expect(try !AutoAnswer(payload: [0x00]).isOn)
        #expect(AutoPlayPause.set(false) == Packet(Functions.autoPlayPause, .setGet, [0x00]))
    }

    @Test func shortcutButtonAndItsChoices() throws {
        let button = try ShortcutButton(payload: [0x80, 0x09, 0x10, 0x00, 0x09, 0x40, 0x0a])
        #expect(button.action == .spotifyTap)
        #expect(button.supportedActions == [.voiceAssistant, .batteryLevel, .disabled, .spotifyTap, .immersiveAudio])
        #expect(try button.setting(.batteryLevel).payload == [0x80, 0x09, 0x03])
        #expect(throws: BMAPError.self) { try button.setting(.trackForward) }
    }

    @Test func noiseCancelling() throws {
        let anc = try NoiseCancelling(payload: [0x0b, 0x00, 0x03])
        #expect(anc.steps == 11)
        #expect(anc.level == 0)
    }

    @Test func currentMode() throws {
        #expect(try CurrentMode(payload: [0x02]).index == 2)
    }
}

@Suite struct ModeConfigTests {
    /// A first-generation slot: 47 bytes.
    static func slot(_ index: UInt8, flags: [UInt8], name: String, tail: [UInt8]) -> [UInt8] {
        let nameBytes = Array(name.utf8) + Array(repeating: 0, count: 32 - name.utf8.count)
        return [index, 0x00, 0x00] + flags + nameBytes + tail
    }

    @Test func presetMode() throws {
        let aware = try ModeConfig(payload: Self.slot(1, flags: [0, 0, 1], name: "Aware", tail: [0, 0, 0, 0x02, 0x0a, 0, 0, 0, 0]))
        #expect(aware.name == "Aware")
        #expect(aware.isPreset && aware.holdsMode && aware.isFavorite)
        #expect(aware.noiseCancellingLevel == 10)
        #expect(aware.immersiveAudio == .off)
    }

    @Test func immersionUsesMotion() throws {
        let immersion = try ModeConfig(payload: Self.slot(2, flags: [0, 0, 1], name: "Immersion", tail: [0, 0, 0, 0, 0, 0, 0x02, 0, 0]))
        #expect(immersion.immersiveAudio == .motion)
    }

    @Test func wearersModeNamedOnThePhone() throws {
        let mode = try ModeConfig(payload: Self.slot(3, flags: [1, 1, 1], name: "None", tail: [0, 0, 0, 0x0d, 0x05, 0, 0x02, 0x01, 0]))
        #expect(mode.isEditable && mode.holdsMode && mode.isFavorite)
        #expect(mode.displayName == "Custom")
        #expect(mode.noiseCancellingLevel == 5)
    }

    /// Bose's app named this mode Commute through its voice prompt, 7, and
    /// showed a mode made here with that prompt as Commute too.
    @Test func namedByItsVoicePrompt() throws {
        let mode = try ModeConfig(payload: [3, 0x00, 0x07] + [1, 1, 1] + Array("Mac Test".utf8) + Array(repeating: 0, count: 24)
            + [0, 0, 0, 0x0d, 0x05, 0, 0x02, 0x01, 0])
        #expect(mode.modeName?.title == "Commute")
        #expect(mode.displayName == "Commute")
    }

    /// The layout of a rename, checked on first-generation headphones.
    @Test func renamesAWearersMode() throws {
        let mode = try ModeConfig(payload: [3, 0x00, 0x07] + [1, 1, 1] + Array("None".utf8) + Array(repeating: 0, count: 28)
            + [0, 0, 0, 0x0d, 0x05, 0, 0x02, 0x01, 0])
        let workout = try #require(ModeName.named("workout"))
        let packet = try mode.updating(name: workout)
        let name = Array("Workout".utf8) + Array(repeating: 0, count: 25)
        #expect(packet == Packet(Functions.modeConfig, .setGet, [3, 0x00, 0x09] + name + [0x05, 0x00, 0x02, 0x00]))
        #expect(packet.payload.count == 39)
    }

    @Test func changesSettingsKeepingTheRest() throws {
        let mode = try ModeConfig(payload: Self.slot(3, flags: [1, 1, 1], name: "Focus", tail: [0, 0, 0, 0x0d, 0x05, 0, 0x02, 0x01, 0]))
        let payload = try mode.updating(noiseCancellingLevel: 0, windBlock: true).payload
        #expect(Array(payload[35...]) == [0x00, 0x00, 0x02, 0x01])
        #expect(Array(payload[3..<8]) == Array("Focus".utf8))
    }

    @Test func refusesToChangeBosesModes() throws {
        let quiet = try ModeConfig(payload: Self.slot(0, flags: [0, 0, 1], name: "Quiet", tail: Array(repeating: 0, count: 9)))
        #expect(throws: BMAPError.self) { try quiet.updating(windBlock: true) }
    }

    @Test func secondGenerationKeepsItsNoiseCancellingSwitch() throws {
        let mode = try ModeConfig(payload: Self.slot(5, flags: [1, 1, 1], name: "Home", tail: [0, 0, 0, 0x1d, 0x0a, 0, 0, 0x01, 0]) + [0x01])
        #expect(try mode.updating(noiseCancellingLevel: 3).payload.count == 40)
    }

    @Test func emptySlotHoldsNoMode() throws {
        let empty = try ModeConfig(payload: Self.slot(4, flags: [1, 0, 0], name: "None", tail: [0, 0, 0, 0x0d, 0x0a, 0, 0, 0x01, 0]))
        #expect(!empty.holdsMode && !empty.isFavorite)
    }

    /// Creating and deleting a mode, as checked on first-generation headphones.
    @Test func createsAModeInAnEmptySlotAndDeletesIt() throws {
        let empty = try ModeConfig(payload: Self.slot(4, flags: [1, 0, 0], name: "None", tail: [0, 0, 0, 0x0d, 0x0a, 0, 0, 0x01, 0]))
        let name = Array("Focus".utf8) + Array(repeating: 0, count: 27)
        #expect(try empty.updating(name: ModeName.named("Focus"), noiseCancellingLevel: 3) == Packet(Functions.modeConfig, .setGet, [4, 0, 13] + name + [3, 0, 0, 0]))
        #expect(try ModeConfig.delete(4).encoded() == [0x1f, 0x09, 0x05, 0x01, 0x04])
    }

    @Test func favoriteModes() throws {
        let favorites = try FavoriteModes(payload: [0x0a, 0x00, 0x0f])
        #expect(favorites.capacity == 10)
        #expect(favorites.indexes == [0, 1, 2, 3])
        #expect(try favorites.setting([0, 1, 2, 3, 4]).payload == [0x0a, 0x00, 0x1f])
        #expect(throws: BMAPError.self) { try favorites.setting([]) }
    }

    @Test func secondGenerationAddsAByte() throws {
        let payload = Self.slot(0, flags: [0, 0, 1], name: "Quiet", tail: [0, 0, 0, 0, 0, 0, 0, 0, 0]) + [0x01]
        #expect(try ModeConfig(payload: payload).name == "Quiet")
    }

    @Test func refusesShortPayloads() {
        #expect(throws: BMAPError.self) { try ModeConfig(payload: [0x00, 0x00]) }
    }
}

@Suite struct DeviceTests {
    static let mac = BluetoothAddress([0x11, 0x22, 0x33, 0x44, 0x55, 0x66])!
    static let phone = BluetoothAddress([0xa1, 0xb2, 0xc3, 0xd4, 0xe5, 0xf6])!

    @Test func pairedDeviceList() throws {
        let list = try PairedDevices(payload: [0x03] + Self.mac.bytes + Self.phone.bytes)
        #expect(list.addresses == [Self.mac, Self.phone])
        #expect(throws: BMAPError.self) { try PairedDevices(payload: [0x01, 0x11]) }
    }

    @Test func pairedDeviceDetails() throws {
        let mac = try PairedDevice(payload: Self.mac.bytes + [0x03, 0x02, 0x03] + Array("MacBook Pro".utf8))
        #expect(mac.name == "MacBook Pro")
        #expect(mac.isConnected && mac.isSelf)
        let phone = try PairedDevice(payload: Self.phone.bytes + [0x01, 0x02, 0x03] + Array("iPhone".utf8))
        #expect(phone.isConnected && !phone.isSelf)
    }

    @Test func connectAndDisconnect() {
        #expect(PairedDevice.connect(Self.phone).payload == [0x00] + Self.phone.bytes)
        #expect(PairedDevice.disconnect(Self.phone) == Packet(Functions.disconnectDevice, .start, Self.phone.bytes))
    }

    @Test func audioSource() throws {
        let source = try AudioSource(payload: [0x00, 0x0f, 0x01] + Self.mac.bytes)
        #expect(source.kind == .bluetooth)
        #expect(source.device == Self.mac)
    }

    @Test func addressText() {
        #expect(Self.phone.description == "A1:B2:C3:D4:E5:F6")
        #expect(BluetoothAddress(string: "a1-b2-c3-d4-e5-f6") == Self.phone)
        #expect(BluetoothAddress(string: "A1:B2") == nil)
    }
}
