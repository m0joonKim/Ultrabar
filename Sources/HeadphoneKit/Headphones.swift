import BMAP

/// A typed API over one pair of headphones.
@MainActor
public final class Headphones {
    public let client: BMAPClient
    public let address: String
    public private(set) var identity: ProductIdentity?

    public var model: HeadphoneModel? { identity.flatMap { HeadphoneModel.model(for: $0.productID) } }

    public init(address: String, transport: (any BMAPTransport)? = nil) {
        self.address = address
        client = BMAPClient(transport: transport ?? RFCOMMTransport(address: address))
    }

    /// Opens the connection and asks which product this is.
    @discardableResult
    public func connect() async throws -> ProductIdentity {
        try await client.connect()
        // Some Bose firmware ignores other requests until the protocol version is read.
        try await client.send(Packet(Functions.bmapVersion, .get))
        let identity = try await read(ProductIdentity.self)
        self.identity = identity
        // Not every model takes it; without it, changes are read on demand.
        _ = try? await client.send(Notifications.request)
        return identity
    }

    public func disconnect() {
        client.disconnect()
    }

    public func read<Value: BMAPValue>(_ type: Value.Type) async throws -> Value {
        try await decode(type, client.send(type.get))
    }

    // MARK: Modes

    /// Every mode slot, empty ones included, in slot order.
    public func slots() async throws -> [ModeConfig] {
        var slots: [ModeConfig] = []
        for index in 0..<ModeConfig.slotCount {
            do {
                slots.append(try await decode(ModeConfig.self, client.send(ModeConfig.get(index))))
            } catch BMAPError.device {
                break // Past the last slot.
            }
        }
        return slots
    }

    /// Bose's modes and the wearer's, in slot order.
    public func modes() async throws -> [ModeConfig] {
        try await slots().filter(\.holdsMode)
    }

    /// Makes a mode in the first empty slot and returns it. Without a name it
    /// takes the first one no other mode has.
    public func createMode(
        name: ModeName? = nil,
        noiseCancellingLevel: Int = 0,
        immersiveAudio: ModeConfig.ImmersiveAudio = .off,
        windBlock: Bool = false
    ) async throws -> ModeConfig {
        let slots = try await slots()
        guard let empty = slots.first(where: { !$0.holdsMode }) else {
            throw BMAPError.invalidArgument("Every mode slot is taken; delete a mode first")
        }
        let taken = Set(slots.filter(\.holdsMode).compactMap(\.modeName))
        let name = name ?? ModeName.all.first { !taken.contains($0) } ?? ModeName.all[0]
        return try await decode(ModeConfig.self, client.send(empty.updating(
            name: name, noiseCancellingLevel: noiseCancellingLevel,
            immersiveAudio: immersiveAudio, windBlock: windBlock
        )))
    }

    /// Deletes one of the wearer's modes. When it's in use, Quiet takes over first.
    public func deleteMode(_ mode: ModeConfig) async throws {
        guard !mode.isPreset else { throw BMAPError.invalidArgument("\(mode.displayName) is one of Bose's modes") }
        if try await read(CurrentMode.self).index == mode.index {
            try await selectMode(0)
        }
        try await client.send(ModeConfig.delete(mode.index))
    }

    /// Adds a mode to, or removes it from, the ones the button cycles through.
    @discardableResult
    public func setFavorite(_ mode: ModeConfig, _ isFavorite: Bool) async throws -> FavoriteModes {
        let favorites = try await read(FavoriteModes.self)
        var indexes = favorites.indexes
        if isFavorite { indexes.insert(mode.index) } else { indexes.remove(mode.index) }
        return try await decode(FavoriteModes.self, client.send(favorites.setting(indexes)))
    }

    public func selectMode(_ index: UInt8, announce: Bool = false) async throws {
        try await client.send(CurrentMode.select(index, announce: announce))
    }

    /// Changes one of the wearer's modes and returns it as stored. When it's
    /// the mode in use, it's selected again so the change is heard at once.
    @discardableResult
    public func updateMode(
        _ mode: ModeConfig,
        name: ModeName? = nil,
        noiseCancellingLevel: Int? = nil,
        immersiveAudio: ModeConfig.ImmersiveAudio? = nil,
        windBlock: Bool? = nil
    ) async throws -> ModeConfig {
        let packet = try mode.updating(
            name: name, noiseCancellingLevel: noiseCancellingLevel,
            immersiveAudio: immersiveAudio, windBlock: windBlock
        )
        let updated = try await decode(ModeConfig.self, client.send(packet))
        if try await read(CurrentMode.self).index == mode.index {
            try await selectMode(mode.index)
        }
        return updated
    }

    // MARK: Settings

    @discardableResult
    public func setEqualizer(_ band: Equalizer.Band, to value: Int) async throws -> Equalizer {
        try await decode(Equalizer.self, client.send(Equalizer.set(band, to: value)))
    }

    @discardableResult
    public func set<Setting: OnOffSetting>(_ type: Setting.Type, _ isOn: Bool) async throws -> Setting {
        try await decode(type, client.send(type.set(isOn)))
    }

    @discardableResult
    public func setVoicePrompts(_ isOn: Bool, keeping current: VoicePrompts) async throws -> VoicePrompts {
        try await decode(VoicePrompts.self, client.send(current.setting(isOn: isOn)))
    }

    @discardableResult
    public func setSidetone(_ level: Sidetone.Level) async throws -> Sidetone {
        try await decode(Sidetone.self, client.send(Sidetone.set(level)))
    }

    @discardableResult
    public func setShortcut(_ action: ShortcutButton.Action, on button: ShortcutButton) async throws -> ShortcutButton {
        try await decode(ShortcutButton.self, client.send(button.setting(action)))
    }

    @discardableResult
    public func rename(to name: String) async throws -> ProductName {
        try await decode(ProductName.self, client.send(ProductName.set(name)))
    }

    // MARK: Devices

    /// The paired devices with their names and connection state.
    public func pairedDevices() async throws -> [PairedDevice] {
        let list = try await read(PairedDevices.self)
        var devices: [PairedDevice] = []
        for address in list.addresses {
            devices.append(try await decode(PairedDevice.self, client.send(PairedDevice.get(address))))
        }
        return devices
    }

    /// Connecting takes a few seconds; the headphones answer once it's done.
    public func connectDevice(_ address: BluetoothAddress) async throws {
        try await client.send(PairedDevice.connect(address), timeout: .seconds(15))
    }

    public func disconnectDevice(_ address: BluetoothAddress) async throws {
        try await client.send(PairedDevice.disconnect(address), timeout: .seconds(15))
    }

    // MARK: -

    private func decode<Value: BMAPValue>(_ type: Value.Type, _ packet: Packet) throws -> Value {
        try Value(payload: packet.payload)
    }
}
