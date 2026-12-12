/// The functions this library uses, by block.
///
/// Addresses and layouts are checked against a QuietComfort Ultra Headphones
/// (product 0x4066, firmware 1.6.7) where `docs/PROTOCOL.md` says so.
public enum Functions {
    // Block 0: product information.
    public static let bmapVersion = FunctionAddress(0, 1)
    public static let productID = FunctionAddress(0, 3)
    public static let firmwareVersion = FunctionAddress(0, 5)

    // Block 1: settings.
    public static let productName = FunctionAddress(1, 2)
    public static let voicePrompts = FunctionAddress(1, 3)
    public static let noiseCancelling = FunctionAddress(1, 5)
    public static let equalizer = FunctionAddress(1, 7)
    public static let buttons = FunctionAddress(1, 9)
    public static let multipoint = FunctionAddress(1, 10)
    public static let sidetone = FunctionAddress(1, 11)
    public static let autoPlayPause = FunctionAddress(1, 24)
    public static let autoAnswer = FunctionAddress(1, 27)

    // Block 2: status.
    public static let battery = FunctionAddress(2, 2)

    // Block 4: device management.
    public static let connectDevice = FunctionAddress(4, 1)
    public static let disconnectDevice = FunctionAddress(4, 2)
    public static let pairedDevices = FunctionAddress(4, 4)
    public static let deviceInfo = FunctionAddress(4, 5)

    // Block 5: audio management.
    public static let audioSource = FunctionAddress(5, 1)

    // Block 9: notifications.
    public static let notifications = FunctionAddress(9, 2)

    // Block 31: audio modes.
    public static let currentMode = FunctionAddress(31, 3)
    public static let modeConfig = FunctionAddress(31, 6)
    public static let favoriteModes = FunctionAddress(31, 8)
    public static let modeReset = FunctionAddress(31, 9)
}
