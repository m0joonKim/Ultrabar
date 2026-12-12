import BMAP
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(HeadphoneController.self) private var headphones
    @Environment(MusicAppPlayer.self) private var musicApp
    @AppStorage(Preferences.menuBarBatteryKey) private var batteryStyle = MenuBarBatteryStyle.percentage
    @AppStorage(Preferences.musicAppKey) private var musicAppChoice = MusicApp.appleMusic.rawValue
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var newName = ""

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, isOn in setLaunchAtLogin(isOn) }
                Picker(selection: $batteryStyle) {
                    Text("Percentage").tag(MenuBarBatteryStyle.percentage)
                    Text("Icon color").tag(MenuBarBatteryStyle.color)
                    Text("Off").tag(MenuBarBatteryStyle.hidden)
                } label: {
                    Text("Battery in menu bar")
                    BatteryStylePreview(style: batteryStyle)
                }
            }

            Section("Music") {
                Picker("Show player for", selection: $musicAppChoice) {
                    Text("None").tag(Preferences.noMusicApp)
                    ForEach(MusicApp.allCases.filter(\.isInstalled)) { app in
                        Text(app.name).tag(app.rawValue)
                    }
                }
                .onChange(of: musicAppChoice) { _, _ in musicApp.show(Preferences.musicApp) }
            }

            Section("Headphones") {
                if headphones.status == .connected {
                    HStack {
                        TextField("Name", text: $newName, prompt: Text(headphones.name ?? ""))
                        Button("Rename") {
                            headphones.rename(to: newName)
                            newName = ""
                        }
                        .disabled(newName.isEmpty || newName.utf8.count > ProductName.maxLength)
                    }
                    LabeledContent("Model", value: headphones.model?.name ?? "—")
                    LabeledContent("Firmware", value: headphones.firmware ?? "—")
                } else {
                    Text("Connect your headphones to change their settings.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setLaunchAtLogin(_ isOn: Bool) {
        do {
            if isOn {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

/// What the menu bar shows with the chosen battery style, in one line under
/// the setting's name, drawn by the menu bar's own label.
private struct BatteryStylePreview: View {
    let style: MenuBarBatteryStyle

    var body: some View {
        HStack(spacing: 12) {
            switch style {
            case .percentage:
                label(battery: 80)
            case .color:
                example(battery: 80, "≥50%")
                example(battery: 35, "21–49%")
                example(battery: 15, "≤20%")
            case .hidden:
                example(battery: 80, "Battery only in the panel")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    /// The label as the menu bar draws it, at the menu bar's size.
    private func label(battery: Int) -> some View {
        MenuBarLabel(battery: battery, isConnected: true, style: style)
            .font(.system(size: 13))
            .foregroundStyle(.primary)
            .accessibilityHidden(true)
    }

    private func example(battery: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            label(battery: battery)
            Text(text)
        }
        .lineLimit(1)
        .fixedSize()
    }
}
