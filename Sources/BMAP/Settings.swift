/// The three-band equalizer.
public struct Equalizer: BMAPValue, Equatable {
    public static let address = Functions.equalizer
    public static let range: ClosedRange<Int> = -10...10

    public enum Band: UInt8, Sendable, CaseIterable {
        case bass = 0
        case mid = 1
        case treble = 2
    }

    public var bass: Int
    public var mid: Int
    public var treble: Int

    /// The presets Bose's app offers. It sends them as plain band values,
    /// read here from the headphones as each was picked, so a preset is
    /// known only by its values.
    public enum Preset: String, Sendable, CaseIterable {
        case bassBoost = "bass-boost"
        case bassReducer = "bass-reducer"
        case trebleBoost = "treble-boost"
        case trebleReducer = "treble-reducer"

        public var title: String {
            switch self {
            case .bassBoost: "Bass Boost"
            case .bassReducer: "Bass Reducer"
            case .trebleBoost: "Treble Boost"
            case .trebleReducer: "Treble Reducer"
            }
        }

        public var equalizer: Equalizer {
            switch self {
            case .bassBoost: Equalizer(bass: 8, mid: 0, treble: 0)
            case .bassReducer: Equalizer(bass: -8, mid: -2, treble: 0)
            case .trebleBoost: Equalizer(bass: 0, mid: 0, treble: 6)
            case .trebleReducer: Equalizer(bass: 0, mid: -2, treble: -6)
            }
        }
    }

    /// The preset with these values, if any, however they were set.
    public var preset: Preset? {
        Preset.allCases.first { $0.equalizer == self }
    }

    public init(bass: Int, mid: Int, treble: Int) {
        self.bass = bass
        self.mid = mid
        self.treble = treble
    }

    public subscript(band: Band) -> Int {
        get {
            switch band {
            case .bass: bass
            case .mid: mid
            case .treble: treble
            }
        }
        set {
            switch band {
            case .bass: bass = newValue
            case .mid: mid = newValue
            case .treble: treble = newValue
            }
        }
    }

    /// Four bytes a band: minimum, maximum, value (all signed) and band ID.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 12, payload.count % 4 == 0 else { throw .malformed(Self.address, payload: payload) }
        var values: [Band: Int] = [:]
        for offset in stride(from: 0, to: payload.count, by: 4) {
            if let band = Band(rawValue: payload[offset + 3]) {
                values[band] = Int(Int8(bitPattern: payload[offset + 2]))
            }
        }
        guard let bass = values[.bass], let mid = values[.mid], let treble = values[.treble] else {
            throw .malformed(Self.address, payload: payload)
        }
        self.init(bass: bass, mid: mid, treble: treble)
    }

    /// Sets one band; the headphones answer with all three.
    public static func set(_ band: Band, to value: Int) throws(BMAPError) -> Packet {
        guard range.contains(value) else { throw .invalidArgument("EQ values go from -10 to 10") }
        return Packet(address, .setGet, [UInt8(bitPattern: Int8(value)), band.rawValue])
    }
}

/// Spoken prompts, such as the mode name when it changes, and their language.
public struct VoicePrompts: BMAPValue, Equatable {
    public static let address = Functions.voicePrompts
    private static let enabledBit: UInt8 = 1 << 5
    private static let languageMask: UInt8 = 0x1f

    public let isOn: Bool
    public let language: UInt8

    public init(isOn: Bool, language: UInt8) {
        self.isOn = isOn
        self.language = language
    }

    public init(payload: [UInt8]) throws(BMAPError) {
        guard let byte = payload.first else { throw .malformed(Self.address, payload: payload) }
        self.init(isOn: byte & Self.enabledBit != 0, language: byte & Self.languageMask)
    }

    /// Turns prompts on or off, keeping the language.
    public func setting(isOn: Bool) -> Packet {
        Packet(Self.address, .setGet, [language | (isOn ? Self.enabledBit : 0)])
    }

    public static let languageNames: [UInt8: String] = [
        0: "English (UK)", 1: "English (US)", 2: "French", 3: "Italian", 4: "German",
        5: "Spanish (EU)", 6: "Spanish (MX)", 7: "Portuguese (BR)", 8: "Mandarin", 9: "Korean",
        10: "Russian", 11: "Polish", 12: "Hebrew", 13: "Turkish", 14: "Dutch", 15: "Japanese",
        16: "Cantonese", 17: "Arabic", 18: "Swedish", 19: "Danish", 20: "Norwegian",
        21: "Finnish", 22: "Hindi",
    ]
}

/// How much of your own voice you hear during calls.
public struct Sidetone: BMAPValue, Equatable {
    public static let address = Functions.sidetone

    public enum Level: UInt8, Sendable, CaseIterable {
        case off = 0
        case high = 1
        case medium = 2
        case low = 3
    }

    public let level: Level

    public init(level: Level) {
        self.level = level
    }

    /// `persist, level, supported levels`.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 2, let level = Level(rawValue: payload[1]) else {
            throw .malformed(Self.address, payload: payload)
        }
        self.level = level
    }

    public static func set(_ level: Level) -> Packet {
        Packet(address, .setGet, [0x01, level.rawValue])
    }
}

/// Lets the headphones stay connected to two devices at once.
public struct Multipoint: OnOffSetting {
    public static let address = Functions.multipoint
    public let isOn: Bool
    public init(isOn: Bool) { self.isOn = isOn }
}

/// Pauses audio when the headphones come off, and resumes it when they go back on.
public struct AutoPlayPause: OnOffSetting {
    public static let address = Functions.autoPlayPause
    public let isOn: Bool
    public init(isOn: Bool) { self.isOn = isOn }
}

/// Answers calls when the headphones go on.
public struct AutoAnswer: OnOffSetting {
    public static let address = Functions.autoAnswer
    public let isOn: Bool
    public init(isOn: Bool) { self.isOn = isOn }
}

/// The noise cancelling level of the current mode, read-only: changing it
/// directly needs authentication.
public struct NoiseCancelling: BMAPValue, Equatable {
    public static let address = Functions.noiseCancelling

    /// The number of steps, such as 11 for levels 0 through 10.
    public let steps: Int
    /// 0 cancels the most noise; the last step lets in the most outside sound.
    public let level: Int

    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 2 else { throw .malformed(Self.address, payload: payload) }
        steps = Int(payload[0])
        level = Int(payload[1])
    }
}
