import BMAP
import Foundation
import HeadphoneKit
import MacAudio
import Observation

/// The state of the connected headphones, kept in sync with what they report,
/// and the changes the panel asks for.
@MainActor
@Observable
final class HeadphoneController {
    enum Status: Equatable {
        case searching
        case connected
        /// No supported headphones are connected to this Mac.
        case notFound
    }

    private(set) var status: Status = .searching
    private(set) var model: HeadphoneModel?
    private(set) var name: String?
    private(set) var firmware: String?
    private(set) var battery: Int?
    private(set) var modes: [ModeConfig] = []
    private(set) var currentModeIndex: UInt8?
    /// Whether the panel shows the settings of the mode in use, opened for a
    /// mode just made.
    var showsModeSettings = false
    private(set) var equalizer: Equalizer?
    private(set) var multipoint: Bool?
    private(set) var autoPlayPause: Bool?
    private(set) var autoAnswer: Bool?
    private(set) var voicePrompts: VoicePrompts?
    private(set) var sidetone: Sidetone.Level?
    private(set) var shortcut: ShortcutButton?
    private(set) var devices: [PairedDevice] = []
    /// The last change the headphones refused, to show briefly.
    var lastError: String?

    var currentMode: ModeConfig? { modes.first { $0.index == currentModeIndex } }

    private var headphones: Headphones?
    private var deviceObserver: AudioDeviceListObserver?
    private var updates: Task<Void, Never>?
    private var connecting: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    /// Equalizer bands waiting to be sent, and whether one is on its way.
    private var pendingEqualizer: [Equalizer.Band: Int] = [:]
    private var isSendingEqualizer = false
    /// The panel's sections that are open, read often while they are.
    private var openSections: Set<PanelSection> = []

    @ObservationIgnored
    private var lastAddress: String? {
        get { UserDefaults.standard.string(forKey: Preferences.lastHeadphonesAddressKey) }
        set { UserDefaults.standard.set(newValue, forKey: Preferences.lastHeadphonesAddressKey) }
    }

    func start() {
        deviceObserver = AudioDeviceListObserver { [weak self] in
            // Give the headphones a moment after their audio connects.
            Task { @MainActor in self?.connect(after: .seconds(3)) }
        }
        connect()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self?.tick()
            }
        }
    }

    /// Looks for headphones unless already connected.
    func connect(after delay: Duration = .zero) {
        guard headphones == nil, connecting == nil else { return }
        connecting = Task { [weak self] in
            try? await Task.sleep(for: delay)
            await self?.findAndAttach()
        }
    }

    /// Reads what can change without the headphones saying so, such as when
    /// the panel opens.
    func refresh() {
        guard let headphones else {
            connect()
            return
        }
        Task {
            _ = try? await headphones.client.send(BatteryLevel.get)
            _ = try? await headphones.client.send(CurrentMode.get)
            // Modes may have been made, changed or deleted in Bose's app.
            await reloadModes()
        }
    }

    // MARK: Changes

    func selectMode(_ index: UInt8) {
        let previous = currentModeIndex
        currentModeIndex = index
        perform(revert: { $0.currentModeIndex = previous }) {
            try await $0.selectMode(index)
        }
    }

    /// Changes one of the wearer's modes, keeping what isn't given.
    func updateMode(
        _ mode: ModeConfig,
        name: ModeName? = nil,
        noiseCancellingLevel: Int? = nil,
        immersiveAudio: ModeConfig.ImmersiveAudio? = nil,
        windBlock: Bool? = nil
    ) {
        perform { headphones in
            let updated = try await headphones.updateMode(
                mode, name: name, noiseCancellingLevel: noiseCancellingLevel,
                immersiveAudio: immersiveAudio, windBlock: windBlock
            )
            if let position = self.modes.firstIndex(where: { $0.index == updated.index }) {
                self.modes[position] = updated
            }
        }
    }

    /// Names that no mode has yet.
    var unusedModeNames: [ModeName] {
        let taken = Set(modes.compactMap(\.modeName))
        return ModeName.all.filter { !taken.contains($0) }
    }

    /// Makes a mode like the one in use, switches to it and opens its settings.
    func createMode(named name: ModeName) {
        let template = currentMode
        perform { headphones in
            let mode = try await headphones.createMode(
                name: name,
                noiseCancellingLevel: template?.noiseCancellingLevel ?? 0,
                immersiveAudio: template?.immersiveAudio ?? .off,
                windBlock: template?.windBlock ?? false
            )
            try await headphones.selectMode(mode.index)
            await self.reloadModes()
            self.currentModeIndex = mode.index
            self.showsModeSettings = true
        }
    }

    func deleteMode(_ mode: ModeConfig) {
        perform { headphones in
            try await headphones.deleteMode(mode)
            await self.reloadModes()
            _ = try? await headphones.client.send(CurrentMode.get)
        }
    }

    func setFavorite(_ mode: ModeConfig, _ isFavorite: Bool) {
        perform { headphones in
            try await headphones.setFavorite(mode, isFavorite)
            await self.reloadModes()
        }
    }

    func reloadModes() async {
        guard let headphones, let fresh = try? await headphones.modes(), fresh != modes else { return }
        modes = fresh
    }

    /// While the panel is open, reads what Bose's app may have changed, which
    /// the headphones don't report even when asked to: the mode in use every
    /// second, the list of modes every three, the equalizer every half second
    /// and the settings every second while their sections are open, and the
    /// devices every two seconds while theirs is. The list of modes is ten
    /// reads, so it's read less often, but at once when the mode in use is
    /// one the list doesn't have yet, as when Bose's app makes one.
    func startWatching() {
        refresh()
        watching?.cancel()
        watching = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                tick += 1
                guard !Task.isCancelled, let self, let headphones = self.headphones else { continue }
                var reads: [Packet] = []
                if tick % 2 == 0 { reads.append(CurrentMode.get) }
                if self.openSections.contains(.equalizer) { reads.append(Equalizer.get) }
                if tick % 2 == 0, self.openSections.contains(.settings) { reads += Self.settingsReads }
                // The answers arrive through `apply`.
                for packet in reads {
                    _ = try? await headphones.client.send(packet)
                }
                if tick % 6 == 0 || (self.currentModeIndex != nil && self.currentMode == nil) {
                    await self.reloadModes()
                }
                if tick % 4 == 0, self.openSections.contains(.devices) { await self.loadDevices() }
            }
        }
    }

    /// Reads a section's contents when it opens, and often while it's open.
    func setSection(_ section: PanelSection, isOpen: Bool) {
        guard isOpen else {
            openSections.remove(section)
            return
        }
        guard openSections.insert(section).inserted, let headphones else { return }
        Task {
            switch section {
            case .equalizer: _ = try? await headphones.client.send(Equalizer.get)
            case .settings:
                for packet in Self.settingsReads { _ = try? await headphones.client.send(packet) }
            case .devices: await loadDevices()
            }
        }
    }

    func stopWatching() {
        watching?.cancel()
        watching = nil
    }

    /// Sets a band at once in the panel, and on the headphones as soon as
    /// they've taken the last change, so that dragging a slider is heard as
    /// it moves. Values dragged past while a change is on its way are
    /// skipped; only the latest is sent.
    func setEqualizer(_ band: Equalizer.Band, to value: Int) {
        equalizer?[band] = value
        pendingEqualizer[band] = value
        sendEqualizer()
    }

    private func sendEqualizer() {
        guard !isSendingEqualizer, let headphones, let (band, value) = pendingEqualizer.first else { return }
        pendingEqualizer[band] = nil
        isSendingEqualizer = true
        Task {
            do {
                try await headphones.setEqualizer(band, to: value)
            } catch {
                lastError = String(describing: error)
                pendingEqualizer = [:]
            }
            isSendingEqualizer = false
            if pendingEqualizer.isEmpty {
                // All sent, or one refused: show what the headphones have.
                _ = try? await headphones.client.send(Equalizer.get)
            } else {
                sendEqualizer()
            }
        }
    }

    func setEqualizer(_ values: Equalizer) {
        for band in Equalizer.Band.allCases where equalizer?[band] != values[band] {
            setEqualizer(band, to: values[band])
        }
    }

    func setMultipoint(_ isOn: Bool) {
        let previous = multipoint
        multipoint = isOn
        perform(revert: { $0.multipoint = previous }) { try await $0.set(Multipoint.self, isOn) }
    }

    func setAutoPlayPause(_ isOn: Bool) {
        let previous = autoPlayPause
        autoPlayPause = isOn
        perform(revert: { $0.autoPlayPause = previous }) { try await $0.set(AutoPlayPause.self, isOn) }
    }

    func setAutoAnswer(_ isOn: Bool) {
        let previous = autoAnswer
        autoAnswer = isOn
        perform(revert: { $0.autoAnswer = previous }) { try await $0.set(AutoAnswer.self, isOn) }
    }

    func setVoicePrompts(_ isOn: Bool) {
        guard let current = voicePrompts else { return }
        voicePrompts = VoicePrompts(isOn: isOn, language: current.language)
        perform(revert: { $0.voicePrompts = current }) { try await $0.setVoicePrompts(isOn, keeping: current) }
    }

    func setSidetone(_ level: Sidetone.Level) {
        let previous = sidetone
        sidetone = level
        perform(revert: { $0.sidetone = previous }) { try await $0.setSidetone(level) }
    }

    func setShortcut(_ action: ShortcutButton.Action) {
        guard let button = shortcut else { return }
        perform { try await $0.setShortcut(action, on: button) }
    }

    func rename(to newName: String) {
        let previous = name
        name = newName
        perform(revert: { $0.name = previous }) { try await $0.rename(to: newName) }
    }

    func connectDevice(_ device: PairedDevice) {
        perform { headphones in
            try await headphones.connectDevice(device.bluetoothAddress)
            await self.loadDevices()
        }
    }

    func disconnectDevice(_ device: PairedDevice) {
        perform { headphones in
            try await headphones.disconnectDevice(device.bluetoothAddress)
            await self.loadDevices()
        }
    }

    func loadDevices() async {
        guard let headphones else { return }
        devices = (try? await headphones.pairedDevices()) ?? devices
    }

    // MARK: -

    /// Runs a change; when the headphones refuse it, undoes the optimistic
    /// update and says why.
    private func perform(
        revert: ((HeadphoneController) -> Void)? = nil,
        _ change: @escaping @MainActor (Headphones) async throws -> Void
    ) {
        guard let headphones else { return }
        Task {
            do {
                try await change(headphones)
            } catch {
                revert?(self)
                lastError = String(describing: error)
            }
        }
    }

    private func findAndAttach() async {
        status = .searching
        let found = await Discovery.findHeadphones(preferring: lastAddress)
        // The search is over: a drop from here on can start another.
        connecting = nil
        guard let found else {
            status = .notFound
            return
        }
        attach(found)
        await loadEverything()
    }

    private func attach(_ found: Headphones) {
        headphones = found
        lastAddress = found.address
        model = found.model
        status = .connected
        found.client.onDisconnect = { [weak self] in self?.detach() }
        let stream = found.client.updates
        updates = Task { [weak self] in
            for await packet in stream {
                self?.apply(packet)
            }
        }
    }

    /// Forgets the headphones that went away and everything read from them.
    private func detach() {
        updates?.cancel()
        updates = nil
        headphones = nil
        status = .notFound
        model = nil
        name = nil
        firmware = nil
        battery = nil
        modes = []
        currentModeIndex = nil
        showsModeSettings = false
        equalizer = nil
        multipoint = nil
        autoPlayPause = nil
        autoAnswer = nil
        voicePrompts = nil
        sidetone = nil
        shortcut = nil
        devices = []
        // The headphones may come back on their own, such as after a restart.
        connect(after: .seconds(5))
    }

    private static let settingsReads: [Packet] = [
        ProductName.get, Multipoint.get, AutoPlayPause.get, AutoAnswer.get, VoicePrompts.get, Sidetone.get, ShortcutButton.get,
    ]

    /// Asks for every value; the answers arrive through `apply`.
    private func loadEverything() async {
        guard let headphones else { return }
        let reads: [Packet] = [
            ProductName.get, FirmwareVersion.get, BatteryLevel.get, CurrentMode.get, Equalizer.get,
            Multipoint.get, AutoPlayPause.get, AutoAnswer.get, VoicePrompts.get, Sidetone.get, ShortcutButton.get,
        ]
        for packet in reads {
            // A model may not have every function; skip what it refuses.
            _ = try? await headphones.client.send(packet)
        }
        modes = (try? await headphones.modes()) ?? []
        await loadDevices()
    }

    private func apply(_ packet: Packet) {
        do {
            if let value = try BatteryLevel.decode(packet) { battery = value.percent }
            else if let value = try CurrentMode.decode(packet) { currentModeIndex = value.index }
            else if let value = try Equalizer.decode(packet) {
                // While bands are on their way, one at a time, each answer
                // still has the old values of the bands after it; showing
                // them would throw the sliders back and forth. The next
                // read, once all are sent, shows what the headphones have.
                guard !isSendingEqualizer, pendingEqualizer.isEmpty else { return }
                equalizer = value
            }
            else if let value = try ProductName.decode(packet) { name = value.name }
            else if let value = try FirmwareVersion.decode(packet) { firmware = value.version }
            else if let value = try Multipoint.decode(packet) { multipoint = value.isOn }
            else if let value = try AutoPlayPause.decode(packet) { autoPlayPause = value.isOn }
            else if let value = try AutoAnswer.decode(packet) { autoAnswer = value.isOn }
            else if let value = try VoicePrompts.decode(packet) { voicePrompts = value }
            else if let value = try Sidetone.decode(packet) { sidetone = value.level }
            else if let value = try ShortcutButton.decode(packet) { shortcut = value }
            else if let value = try ModeConfig.decode(packet) { applyMode(value) }
        } catch {
            // A layout this app doesn't know; keep the last good value.
        }
    }

    /// Keeps the list in step with one slot as the headphones report it.
    private func applyMode(_ slot: ModeConfig) {
        modes.removeAll { $0.index == slot.index }
        if slot.holdsMode {
            modes.append(slot)
            modes.sort { $0.index < $1.index }
        }
    }

    private func tick() {
        if headphones == nil {
            connect()
        } else {
            refresh()
        }
    }
}

/// The panel's sections whose contents are read while open.
enum PanelSection: Hashable {
    case equalizer
    case settings
    case devices
}
