import Foundation

/// Keys of the app's settings in `UserDefaults`.
enum Preferences {
    static let musicAppKey = "musicApp"
    static let menuBarBatteryKey = "menuBarBattery"
    /// The headphones last connected, tried first when looking for them.
    static let lastHeadphonesAddressKey = "lastHeadphonesAddress"
    /// The equalizer presets the wearer saved.
    static let customPresetsKey = "customEqualizerPresets"
    /// The value of `musicAppKey` for no music app.
    static let noMusicApp = "none"

    /// The music app to show in the panel; Music by default.
    static var musicApp: MusicApp? {
        switch UserDefaults.standard.string(forKey: musicAppKey) {
        case nil: .appleMusic
        case let value?: MusicApp(rawValue: value)
        }
    }
}

/// How the menu bar item shows the headphones' battery.
enum MenuBarBatteryStyle: String, CaseIterable, Identifiable {
    /// The headphones icon and the percentage.
    case percentage
    /// The headphones icon, yellow below half charge and red at 20% or less.
    case color
    /// The headphones icon alone.
    case hidden

    var id: String { rawValue }
}
