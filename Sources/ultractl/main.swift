import BMAP
import AppKit
import HeadphoneKit

let usage = """
    Usage: ultractl [--address AA:BB:CC:DD:EE:FF] <command>

    Commands:
      status                          Model, battery, mode and settings
      battery                         Battery level in percent
      modes                           List the modes
      mode <number|name|next>         Switch modes (numbers as in `modes`)
      new-mode [<name>]               Make a mode in a free slot (Commute, Workout, Focus, …)
      delete-mode <number>            Delete one of your own modes
      favorite <number> <on|off>      Whether the headphones' button switches to a mode
      edit-mode <number> [name=<Bose name>] [anc=<0-10>] [immersive=off|still|motion] [wind=on|off]
                                      Change one of your own modes (anc 10 cancels the most)
      eq [<bass> <mid> <treble>]      Show or set the equalizer (-10 to 10)
      eq <preset>                     bass-boost, bass-reducer, treble-boost or treble-reducer
      devices                         List paired devices
      set <setting> <on|off>          multipoint, auto-pause, auto-answer, voice-prompts
      sidetone [off|low|medium|high]  Show or set how much of your voice you hear on calls
      shortcut [<action>]             Show or set the shortcut button
      name [<new name>]               Show or rename the headphones
      watch [<hex packet>…]           Send the packets, then print everything the headphones report
      raw <hex bytes>                 Send one BMAP packet and print the answer
    """

struct UsageError: Error, CustomStringConvertible {
    let description: String
}

@MainActor
func run(_ arguments: [String]) async throws {
    var arguments = arguments
    var address: String?
    if let flag = arguments.firstIndex(of: "--address") {
        guard arguments.indices.contains(flag + 1) else { throw UsageError(description: usage) }
        address = arguments[flag + 1]
        arguments.removeSubrange(flag...(flag + 1))
    }
    guard let command = arguments.first, command != "help", command != "--help" else {
        print(usage)
        return
    }
    let args = Array(arguments.dropFirst())

    let headphones: Headphones
    if let address {
        // Opening the channel to headphones playing for another device would
        // pull them away from it.
        let normalized = Discovery.normalized(address)
        guard Discovery.connectedAudioDevices().contains(where: { $0.address == normalized }) else {
            throw UsageError(description: "\(address) isn't connected to this Mac as an audio device.")
        }
        headphones = Headphones(address: normalized)
        try await headphones.connect()
    } else {
        guard let found = await Discovery.findHeadphones() else {
            throw UsageError(description: ultrabarIsRunning
                ? "Quit Ultrabar first: the headphones take one connection at a time, and the app has it."
                : "No supported Bose headphones are connected to this Mac.")
        }
        headphones = found
    }
    defer { headphones.disconnect() }

    try await Command(headphones: headphones).run(command, args)
}

@MainActor
struct Command {
    let headphones: Headphones

    func run(_ command: String, _ args: [String]) async throws {
        switch command {
        case "status": try await status()
        case "battery": print(try await headphones.read(BatteryLevel.self).percent)
        case "modes": try await listModes()
        case "mode": try await mode(args)
        case "edit-mode": try await editMode(args)
        case "new-mode":
            let name = try args.first.map { title in
                guard let name = ModeName.named(title) else {
                    throw UsageError(description: "Names come from Bose's list: \(ModeName.all.map(\.title).joined(separator: ", "))")
                }
                return name
            }
            let mode = try await headphones.createMode(name: name)
            print("\(mode.index + 1). \(mode.displayName)")
        case "delete-mode":
            try await headphones.deleteMode(ownMode(args.first))
            print("Deleted")
        case "favorite":
            guard args.count == 2, let isOn = parseOnOff(args[1]) else { throw UsageError(description: "Use: ultractl favorite <number> <on|off>") }
            let favorites = try await headphones.setFavorite(ownMode(args[0]), isOn)
            print("Button cycles through: \(favorites.indexes.sorted().map { String($0 + 1) }.joined(separator: ", "))")
        case "eq": try await equalizer(args)
        case "devices": try await devices()
        case "set": try await setSwitch(args)
        case "sidetone": try await sidetone(args)
        case "shortcut": try await shortcut(args)
        case "name": try await name(args)
        case "raw": try await raw(args)
        case "watch":
            setvbuf(stdout, nil, _IOLBF, 0)
            // Optional packets to send first, such as one asking for notifications.
            for hex in args {
                print(try await headphones.client.send(packet(fromHex: hex)))
            }
            print("Printing what the headphones report; Control-C to stop.")
            for await packet in headphones.client.updates {
                print("\(Date.now.formatted(date: .omitted, time: .standard))  \(packet)")
            }
        default: throw UsageError(description: "Unknown command \"\(command)\".\n\n\(usage)")
        }
    }

    private func status() async throws {
        let model = headphones.model
        let firmware = try await headphones.read(FirmwareVersion.self)
        print("Model:       \(model?.name ?? "Unknown")\(model?.isVerified == false ? " (untested)" : "")")
        print("Name:        \(try await headphones.read(ProductName.self).name)")
        print("Firmware:    \(firmware.version)")
        print("Battery:     \(try await headphones.read(BatteryLevel.self).percent)%")
        let current = try await headphones.read(CurrentMode.self).index
        let modes = try await headphones.modes()
        print("Mode:        \(modes.first { $0.index == current }?.displayName ?? "Mode \(current + 1)")")
        let eq = try await headphones.read(Equalizer.self)
        print("Equalizer:   bass \(eq.bass), mid \(eq.mid), treble \(eq.treble)")
        print("Multipoint:  \(onOff(try await headphones.read(Multipoint.self).isOn))")
        print("Auto pause:  \(onOff(try await headphones.read(AutoPlayPause.self).isOn))")
        print("Auto answer: \(onOff(try await headphones.read(AutoAnswer.self).isOn))")
        let prompts = try await headphones.read(VoicePrompts.self)
        let language = VoicePrompts.languageNames[prompts.language] ?? "language \(prompts.language)"
        print("Prompts:     \(onOff(prompts.isOn)), \(language)")
        print("Sidetone:    \(try await headphones.read(Sidetone.self).level)")
    }

    private func listModes() async throws {
        let current = try await headphones.read(CurrentMode.self).index
        for mode in try await headphones.modes() {
            let marker = mode.index == current ? "*" : " "
            let button = mode.isFavorite ? "" : "  [not on button]"
            print("\(marker) \(mode.index + 1). \(mode.displayName)  \(describe(mode))\(button)")
        }
    }

    private func mode(_ args: [String]) async throws {
        guard let target = args.first else { throw UsageError(description: "Which mode? See `ultractl modes`.") }
        let modes = try await headphones.modes()
        let index: UInt8
        if target == "next" {
            guard !modes.isEmpty else { throw UsageError(description: "The headphones have no modes.") }
            let current = try await headphones.read(CurrentMode.self).index
            let position = modes.firstIndex { $0.index == current } ?? -1
            index = modes[(position + 1) % modes.count].index
        } else if let number = Int(target), let mode = modes.first(where: { Int($0.index) + 1 == number }) {
            index = mode.index
        } else if let mode = modes.first(where: { $0.displayName.lowercased() == target.lowercased() }) {
            index = mode.index
        } else {
            throw UsageError(description: "No mode \"\(target)\". See `ultractl modes`.")
        }
        try await headphones.selectMode(index)
        print(modes.first { $0.index == index }?.displayName ?? "Mode \(index + 1)")
    }

    /// A mode by its number in `modes`.
    private func ownMode(_ number: String?) async throws -> ModeConfig {
        guard let number = number.flatMap(Int.init),
              let mode = try await headphones.modes().first(where: { Int($0.index) + 1 == number }) else {
            throw UsageError(description: "Which mode? See `ultractl modes`.")
        }
        return mode
    }

    private func editMode(_ args: [String]) async throws {
        let mode = try await ownMode(args.first)
        var name: ModeName?, level: Int?, immersive: ModeConfig.ImmersiveAudio?, wind: Bool?
        for option in args.dropFirst() {
            let parts = option.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { throw UsageError(description: "Options look like anc=7.") }
            switch parts[0] {
            case "name":
                guard let value = ModeName.named(parts[1]) else {
                    throw UsageError(description: "Names come from Bose's list: \(ModeName.all.map(\.title).joined(separator: ", "))")
                }
                name = value
            case "anc":
                guard let value = Int(parts[1]), (0...10).contains(value) else { throw UsageError(description: "anc goes from 0 to 10.") }
                level = 10 - value
            case "immersive":
                guard let value = ["off": ModeConfig.ImmersiveAudio.off, "still": .still, "motion": .motion][parts[1]] else {
                    throw UsageError(description: "immersive is off, still or motion.")
                }
                immersive = value
            case "wind":
                guard let value = parseOnOff(parts[1]) else { throw UsageError(description: "wind is on or off.") }
                wind = value
            default: throw UsageError(description: "Unknown option \"\(parts[0])\".")
            }
        }
        let updated = try await headphones.updateMode(mode, name: name, noiseCancellingLevel: level, immersiveAudio: immersive, windBlock: wind)
        print("\(updated.index + 1). \(updated.displayName)  \(describe(updated))")
    }

    private func equalizer(_ args: [String]) async throws {
        var eq = try await headphones.read(Equalizer.self)
        if !args.isEmpty {
            let target: Equalizer
            if args.count == 1, let preset = Equalizer.Preset(rawValue: args[0].lowercased()) {
                target = preset.equalizer
            } else {
                let values = args.compactMap(Int.init)
                guard values.count == 3 else { throw UsageError(description: "Give three values (bass, mid and treble) or a preset.") }
                target = Equalizer(bass: values[0], mid: values[1], treble: values[2])
            }
            for band in Equalizer.Band.allCases where eq[band] != target[band] {
                eq = try await headphones.setEqualizer(band, to: target[band])
            }
        }
        print("bass \(eq.bass), mid \(eq.mid), treble \(eq.treble)" + (eq.preset.map { "  (\($0.title))" } ?? ""))
    }

    private func devices() async throws {
        for device in try await headphones.pairedDevices() {
            let state = device.isConnected ? (device.isSelf ? "connected, this Mac" : "connected") : "not connected"
            print("\(device.bluetoothAddress)  \(device.name)  (\(state))")
        }
    }

    private func setSwitch(_ args: [String]) async throws {
        guard args.count == 2, let isOn = parseOnOff(args[1]) else {
            throw UsageError(description: "Use: ultractl set <setting> <on|off>")
        }
        switch args[0] {
        case "multipoint": try await headphones.set(Multipoint.self, isOn)
        case "auto-pause": try await headphones.set(AutoPlayPause.self, isOn)
        case "auto-answer": try await headphones.set(AutoAnswer.self, isOn)
        case "voice-prompts":
            try await headphones.setVoicePrompts(isOn, keeping: headphones.read(VoicePrompts.self))
        default: throw UsageError(description: "Unknown setting \"\(args[0])\".")
        }
        print("\(args[0]) \(onOff(isOn))")
    }

    private func sidetone(_ args: [String]) async throws {
        if let name = args.first {
            guard let level = Sidetone.Level.allCases.first(where: { "\($0)" == name }) else {
                throw UsageError(description: "Use off, low, medium or high.")
            }
            try await headphones.setSidetone(level)
        }
        print(try await headphones.read(Sidetone.self).level)
    }

    private func shortcut(_ args: [String]) async throws {
        var button = try await headphones.read(ShortcutButton.self)
        if let name = args.first {
            guard let action = button.supportedActions.first(where: { "\($0)".lowercased() == name.lowercased() }) else {
                throw UsageError(description: "Choose one of: \(button.supportedActions.map { "\($0)" }.joined(separator: ", "))")
            }
            button = try await headphones.setShortcut(action, on: button)
        }
        print("Shortcut: \(button.action.map { "\($0)" } ?? "action \(button.actionID)")")
        print("Choices:  \(button.supportedActions.map { "\($0)" }.joined(separator: ", "))")
    }

    private func name(_ args: [String]) async throws {
        if !args.isEmpty {
            try await headphones.rename(to: args.joined(separator: " "))
        }
        print(try await headphones.read(ProductName.self).name)
    }

    private func raw(_ args: [String]) async throws {
        print(try await headphones.client.send(packet(fromHex: args.joined())))
    }

    /// A packet written as hex: block, function, operator, length, payload.
    private func packet(fromHex hex: String) throws -> Packet {
        let bytes = hex.compactMap(\.hexDigitValue)
        guard bytes.count >= 8, bytes.count % 2 == 0 else { throw UsageError(description: "Give the packet as hex, such as 02020100.") }
        let data = stride(from: 0, to: bytes.count, by: 2).map { UInt8(bytes[$0] << 4 | bytes[$0 + 1]) }
        guard let op = Operator(rawValue: data[2] & 0x0f) else { throw UsageError(description: "Unknown operator.") }
        return Packet(FunctionAddress(data[0], data[1]), op, Array(data.dropFirst(4)))
    }

    private func describe(_ mode: ModeConfig) -> String {
        var parts = ["noise cancelling \(10 - mode.noiseCancellingLevel)/10"]
        if let audio = mode.immersiveAudio, audio != .off { parts.append("immersive audio: \(audio)") }
        if mode.windBlock { parts.append("wind block") }
        return "(\(parts.joined(separator: ", ")))"
    }
}

func onOff(_ isOn: Bool) -> String { isOn ? "on" : "off" }

/// Whether the menu bar app is running, and so holding the headphones'
/// connection.
var ultrabarIsRunning: Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.ultrabar.Ultrabar").isEmpty
}

func parseOnOff(_ text: String) -> Bool? {
    switch text.lowercased() {
    case "on", "true", "1", "yes": true
    case "off", "false", "0", "no": false
    default: nil
    }
}

// IOBluetooth delivers its callbacks on the main run loop, so keep it running.
Task { @MainActor in
    do {
        try await run(Array(CommandLine.arguments.dropFirst()))
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("ultractl: \(error)\n".utf8))
        exit(1)
    }
}
RunLoop.main.run()
