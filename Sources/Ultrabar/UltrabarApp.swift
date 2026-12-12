import SwiftUI

@main
struct UltrabarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(Preferences.menuBarBatteryKey) private var batteryStyle = MenuBarBatteryStyle.percentage

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environment(appDelegate.headphones)
                .environment(appDelegate.volume)
                .environment(appDelegate.musicApp)
                .environment(appDelegate.systemNowPlaying)
                .environment(appDelegate.customPresets)
        } label: {
            MenuBarLabel(
                battery: appDelegate.headphones.battery,
                isConnected: appDelegate.headphones.status == .connected,
                style: batteryStyle
            )
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(appDelegate.headphones)
                .environment(appDelegate.musicApp)
        }
    }
}

/// Owns the app's state and starts it at launch, before any view appears.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let headphones = HeadphoneController()
    let volume = VolumeController()
    let musicApp = MusicAppPlayer()
    let systemNowPlaying = SystemNowPlaying()
    let customPresets = CustomPresets()

    func applicationDidFinishLaunching(_ notification: Notification) {
        headphones.start()
        volume.start()
        systemNowPlaying.start()
        musicApp.show(Preferences.musicApp)
    }
}

struct MenuBarLabel: View {
    let battery: Int?
    let isConnected: Bool
    let style: MenuBarBatteryStyle

    var body: some View {
        HStack(spacing: 4) {
            if isConnected, style == .color, let battery, let color = Self.warningColor(for: battery) {
                Image(nsImage: Self.headphones(in: color))
            } else {
                Image(systemName: isConnected ? "headphones" : "headphones.slash")
            }
            if isConnected, style == .percentage, let battery {
                Text("\(battery)%").monospacedDigit()
            }
        }
        .accessibilityLabel(isConnected ? "Headphones, battery \(battery ?? 0) percent" : "Headphones not connected")
    }

    /// Above half charge the icon looks like the other menu bar icons; below,
    /// it turns yellow, then red.
    static func warningColor(for battery: Int) -> NSColor? {
        switch battery {
        case 50...: nil
        case 21...49: .systemYellow
        default: .systemRed
        }
    }

    /// The menu bar draws images in one color unless they opt out, so the
    /// colored icon is an image that isn't a template.
    private static func headphones(in color: NSColor) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let image = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage()
        image.isTemplate = false
        return image
    }
}

