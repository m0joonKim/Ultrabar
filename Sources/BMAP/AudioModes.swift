/// The listening mode in use, by its slot index.
public struct CurrentMode: BMAPValue, Equatable {
    public static let address = Functions.currentMode

    public let index: UInt8

    public init(index: UInt8) {
        self.index = index
    }

    public init(payload: [UInt8]) throws(BMAPError) {
        guard let index = payload.first else { throw .malformed(Self.address, payload: payload) }
        self.index = index
    }

    /// Switches modes. The headphones say the mode's name when `announce` is on.
    public static func select(_ index: UInt8, announce: Bool = false) -> Packet {
        Packet(address, .start, [index, announce ? 1 : 0])
    }
}

/// One mode slot: Quiet, Aware and Immersion come first, then the modes made
/// in Bose's app, then empty slots.
public struct ModeConfig: BMAPValue, Equatable, Identifiable {
    public static let address = Functions.modeConfig
    /// Slots run from 0 up to, on the QuietComfort Ultra Headphones, 9.
    public static let slotCount: UInt8 = 10

    public enum ImmersiveAudio: UInt8, Sendable {
        case off = 0
        /// Fixed to the room ("Still" in Bose's app).
        case still = 1
        /// Follows your head ("Motion" in Bose's app).
        case motion = 2
    }

    /// Mode names are stored in 32 bytes, ending with a zero.
    public static let maxNameLength = 31
    public static let noiseCancellingRange: ClosedRange<Int> = 0...10

    public let index: UInt8
    public let name: String
    /// Bose's own presets aren't editable; the wearer's modes are.
    public let isEditable: Bool
    /// Whether the slot holds a mode the wearer made.
    public let isConfigured: Bool
    /// Whether the headphones' button cycles through this mode. Others can
    /// still be selected from here.
    public let isFavorite: Bool
    /// 0 cancels the most noise, 10 lets in the most outside sound.
    public let noiseCancellingLevel: Int
    public let immersiveAudio: ImmersiveAudio?
    public let windBlock: Bool
    /// The two bytes that pick the mode's voice prompt. Bose's app names
    /// the mode after it, whatever name is stored.
    private let voicePrompt: [UInt8]
    private let automaticLevel: UInt8
    private let immersiveAudioByte: UInt8
    /// Only the second generation reports, and takes, a noise cancelling switch.
    private let noiseCancellingSwitch: UInt8?

    public var id: UInt8 { index }

    /// One of Bose's modes, such as Quiet.
    public var isPreset: Bool { !isEditable }

    /// Whether the slot holds a mode, rather than being free for a new one.
    public var holdsMode: Bool { isPreset || isConfigured }

    /// The name Bose's app gives the mode, from its voice prompt.
    public var modeName: ModeName? {
        voicePrompt[0] == 0 ? ModeName.all.first { $0.prompt == voicePrompt[1] } : nil
    }

    /// The name to show, the same as in Bose's app where it can be.
    public var displayName: String {
        if isEditable, let modeName { return modeName.title }
        return name.isEmpty || name == "None" ? "Custom" : name
    }

    /// The headphones answer a get for slot n, `get(n)`, with 47 bytes on the
    /// first generation and 48 on the second, which adds a byte at the end:
    ///
    /// ```text
    /// 0      index
    /// 1-2    voice prompt
    /// 3      editable    4  configured    5  favorite
    /// 6-37   name, UTF-8, zero-padded
    /// 38-41  mode type
    /// 42     noise cancelling level   43  automatic level
    /// 44     immersive audio          45  (unknown)
    /// 46     wind block               47  noise cancelling on (2nd gen)
    /// ```
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 47 else { throw .malformed(Self.address, payload: payload) }
        index = payload[0]
        voicePrompt = Array(payload[1...2])
        isEditable = payload[3] != 0
        isConfigured = payload[4] != 0
        isFavorite = payload[5] != 0
        name = Array(payload[6..<38]).bmapString
        noiseCancellingLevel = Int(payload[42])
        automaticLevel = payload[43]
        immersiveAudioByte = payload[44]
        immersiveAudio = ImmersiveAudio(rawValue: payload[44])
        windBlock = payload[46] != 0
        noiseCancellingSwitch = payload.count >= 48 ? payload[47] : nil
    }

    public static func get(_ index: UInt8) -> Packet {
        Packet(address, .get, [index])
    }

    /// Deletes one of the wearer's modes, leaving its slot empty.
    public static func delete(_ index: UInt8) -> Packet {
        Packet(Functions.modeReset, .start, [index])
    }

    /// Changes a wearer's mode, keeping what isn't given. The headphones
    /// answer with the mode as stored.
    ///
    /// ```text
    /// index, voice prompt (2), name (32), noise cancelling level,
    /// automatic level, immersive audio, wind block
    /// [, noise cancelling on — 2nd generation]
    /// ```
    public func updating(
        name newName: ModeName? = nil,
        noiseCancellingLevel newLevel: Int? = nil,
        immersiveAudio newImmersiveAudio: ImmersiveAudio? = nil,
        windBlock newWindBlock: Bool? = nil
    ) throws(BMAPError) -> Packet {
        guard isEditable else { throw .invalidArgument("\(displayName) is one of Bose's modes and can't be changed") }
        // Bose's app stores the name's text too, so both say the same.
        let nameBytes = Array((newName?.title ?? name).utf8.prefix(Self.maxNameLength))
        let level = newLevel ?? noiseCancellingLevel
        guard Self.noiseCancellingRange.contains(level) else {
            throw .invalidArgument("Noise cancelling goes from 0 to 10")
        }
        var payload = [index] + (newName.map { [0, $0.prompt] } ?? voicePrompt)
        payload += nameBytes + Array(repeating: 0, count: 32 - nameBytes.count)
        payload += [
            UInt8(level),
            automaticLevel,
            newImmersiveAudio?.rawValue ?? immersiveAudioByte,
            (newWindBlock ?? windBlock) ? 1 : 0,
        ]
        if let noiseCancellingSwitch {
            payload.append(noiseCancellingSwitch)
        }
        return Packet(Self.address, .setGet, payload)
    }
}

/// A name for a wearer's mode. Bose's app offers names from a list, each with
/// a voice prompt the headphones speak when switching to the mode.
public struct ModeName: Hashable, Sendable, Identifiable {
    /// The second voice prompt byte; the first is 0.
    public let prompt: UInt8
    public let title: String

    public var id: UInt8 { prompt }

    /// The names a wearer's mode can take. Commute (7) and Workout (9) are
    /// checked against Bose's app; the rest follow bosectl's table of voice prompts.
    public static let all: [ModeName] = [
        (7, "Commute"), (8, "Outdoor"), (9, "Workout"), (10, "Home"), (11, "Work"),
        (12, "Music"), (13, "Focus"), (14, "Relax"), (15, "Flight"), (16, "Airport"),
        (17, "Driving"), (18, "Training"), (19, "Gym"), (20, "Run"), (21, "Walk"),
        (22, "Hike"), (23, "Talk"), (24, "Call"), (25, "Whisper"), (26, "Hearing"),
        (27, "Learn"), (28, "Podcast"), (29, "Audiobook"), (30, "Calm"), (31, "Sleep"),
        (32, "Meditate"), (33, "Yoga"), (35, "Stereo"), (36, "Cinema"),
    ].map { ModeName(prompt: $0.0, title: $0.1) }

    public static func named(_ title: String) -> ModeName? {
        all.first { $0.title.lowercased() == title.lowercased() }
    }
}

/// The modes the headphones' button cycles through.
public struct FavoriteModes: BMAPValue, Equatable {
    public static let address = Functions.favoriteModes

    /// How many modes the list can hold.
    public let capacity: UInt8
    public let indexes: Set<UInt8>

    /// `capacity`, then a big-endian bitmap in which bit n stands for slot n.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 3 else { throw .malformed(Self.address, payload: payload) }
        capacity = payload[0]
        let mask = UInt16(payload[1]) << 8 | UInt16(payload[2])
        indexes = Set((0..<16).filter { mask & (1 << $0) != 0 }.map(UInt8.init))
    }

    public func setting(_ newIndexes: Set<UInt8>) throws(BMAPError) -> Packet {
        guard !newIndexes.isEmpty, newIndexes.count <= Int(capacity), newIndexes.allSatisfy({ $0 < 16 }) else {
            throw .invalidArgument("The button can cycle through 1 to \(capacity) modes")
        }
        let mask = newIndexes.reduce(UInt16(0)) { $0 | 1 << UInt16($1) }
        return Packet(Self.address, .setGet, [capacity, UInt8(mask >> 8), UInt8(mask & 0xff)])
    }
}
