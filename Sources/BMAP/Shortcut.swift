/// What the programmable shortcut does: on the QuietComfort Ultra, a long
/// press of the button on the right ear cup.
public struct ShortcutButton: BMAPValue, Equatable {
    public static let address = Functions.buttons

    public enum Action: UInt8, Sendable, CaseIterable {
        case notConfigured = 0
        case voiceAssistant = 1
        case noiseCancellingCycle = 2
        case batteryLevel = 3
        case playPause = 4
        case increaseNoiseCancelling = 5
        case decreaseNoiseCancelling = 6
        case toggleWakeWord = 7
        case switchDevice = 8
        case conversationMode = 9
        case trackForward = 10
        case trackBack = 11
        case fetchNotifications = 12
        case windMode = 13
        case disabled = 14
        case clientInteraction = 15
        case spotifyTap = 16
        case modesCarousel = 17
        case immersiveAudio = 19
        case lineInSwitch = 20
        case linking = 21
    }

    public let button: UInt8
    public let gesture: UInt8
    /// The raw action, which may be one this library has no name for.
    public let actionID: UInt8
    /// The actions this button can be given, in the headphones' order.
    public let supportedActionIDs: [UInt8]

    public var action: Action? { Action(rawValue: actionID) }
    public var supportedActions: [Action] { supportedActionIDs.compactMap(Action.init(rawValue:)) }

    /// `button, gesture, action`, then a big-endian bitmap of supported actions
    /// in which bit n stands for action n.
    public init(payload: [UInt8]) throws(BMAPError) {
        guard payload.count >= 7 else { throw .malformed(Self.address, payload: payload) }
        button = payload[0]
        gesture = payload[1]
        actionID = payload[2]
        let mask = payload[3..<7].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        supportedActionIDs = (0..<32).filter { mask & (1 << $0) != 0 }.map(UInt8.init)
    }

    public func setting(_ action: Action) throws(BMAPError) -> Packet {
        guard supportedActionIDs.contains(action.rawValue) else {
            throw .invalidArgument("This button can't be set to \(action)")
        }
        return Packet(Self.address, .setGet, [button, gesture, action.rawValue])
    }
}
