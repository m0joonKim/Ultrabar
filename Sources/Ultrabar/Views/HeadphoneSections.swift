import BMAP
import SwiftUI

/// The settings that are changed less often, folded away.
struct HeadphoneDetails: View {
    @Environment(HeadphoneController.self) private var headphones
    @State private var showsEqualizer = false
    @State private var showsSettings = false
    @State private var showsDevices = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup("Equalizer", isExpanded: $showsEqualizer) {
                EqualizerView().padding(.top, 6)
            }
            .disclosureGroupStyle(.panelSection { EqualizerResetButton() })
            DisclosureGroup("Headphone Settings", isExpanded: $showsSettings) {
                HeadphoneSettingsView().padding(.top, 6)
            }
            DisclosureGroup("Devices", isExpanded: $showsDevices) {
                DevicesView().padding(.top, 6)
            }
        }
        .onChange(of: showsEqualizer) { headphones.setSection(.equalizer, isOpen: showsEqualizer) }
        .onChange(of: showsSettings) { headphones.setSection(.settings, isOpen: showsSettings) }
        .onChange(of: showsDevices) { headphones.setSection(.devices, isOpen: showsDevices) }
        // The panel opens with its sections folded.
        .onDisappear {
            for section in [PanelSection.equalizer, .settings, .devices] {
                headphones.setSection(section, isOpen: false)
            }
            showsEqualizer = false
            showsSettings = false
            showsDevices = false
            headphones.showsModeSettings = false
        }
        .disclosureGroupStyle(.panelSection)
        .font(.subheadline.weight(.semibold))
    }
}

struct EqualizerView: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        VStack(spacing: 6) {
            if let equalizer = headphones.equalizer {
                ForEach(Equalizer.Band.allCases, id: \.self) { band in
                    EqualizerSlider(band: band, value: equalizer[band]) { headphones.setEqualizer(band, to: $0) }
                }
                PresetGrid(equalizer: equalizer)
                .padding(.top, 2)
            } else {
                Text("Not available").foregroundStyle(.secondary)
            }
        }
        .font(.callout.weight(.regular))
    }
}

/// Puts every band back to 0; shown on the section's title row.
private struct EqualizerResetButton: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        let flat = Equalizer(bass: 0, mid: 0, treble: 0)
        Button("Reset") { headphones.setEqualizer(flat) }
            .controlSize(.small)
            .font(.callout.weight(.regular))
            .disabled(headphones.equalizer == nil || headphones.equalizer == flat)
    }
}

extension Equalizer.Preset {
    /// Short enough for the five preset buttons to fit in a row.
    fileprivate var shortTitle: String {
        switch self {
        case .bassBoost: "Bass +"
        case .bassReducer: "Bass −"
        case .trebleBoost: "Treble +"
        case .trebleReducer: "Treble −"
        }
    }
}

/// A preset button's face, filled in while the bands have the preset's
/// values, however they were set: here or in Bose's app.
private struct PresetLabel: View {
    let title: String
    let isSelected: Bool
    /// Shows a pencil, for a preset that a second click edits.
    var isEditable = false

    var body: some View {
        HStack(spacing: 3) {
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
            if isEditable {
                Image(systemName: "pencil")
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
            .font(.caption)
            .padding(.horizontal, 4)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(
                isSelected ? Color.accentColor : Color.primary.opacity(0.1),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .contentShape(Rectangle())
    }
}

/// Bose's presets in the first row; the wearer's own, and one to save the
/// bands as a new one, in the rows a small arrow unfolds. The sliders show
/// the values in use, so a preset in a folded row stays there. A second
/// click on one of the wearer's presets, as on a mode, opens its editor.
private struct PresetGrid: View {
    @Environment(HeadphoneController.self) private var headphones
    @Environment(CustomPresets.self) private var custom
    let equalizer: Equalizer
    @State private var showsAll = false
    @State private var editor: Editor?

    private enum Slot: Hashable {
        case bose(Equalizer.Preset)
        case custom(UUID)
        case add
    }

    /// What the editor under the buttons is for.
    private enum Editor: Equatable {
        case new
        case preset(UUID)
    }

    private var slots: [Slot] {
        Equalizer.Preset.allCases.map(Slot.bose) + custom.presets.map { .custom($0.id) } + [.add]
    }

    var body: some View {
        VStack(spacing: 8) {
            FoldingGrid(ids: slots, selected: nil, spacing: (6, 6), isExpanded: $showsAll) { slot in
                switch slot {
                case .bose(let preset):
                    presetButton(preset.shortTitle, help: preset.title, isSelected: equalizer.preset == preset) {
                        headphones.setEqualizer(preset.equalizer)
                    }
                case .custom(let id):
                    if let preset = custom.presets.first(where: { $0.id == id }) {
                        let isSelected = equalizer.preset == nil && preset.equalizer == equalizer
                        presetButton(
                            preset.name,
                            help: isSelected ? "\(preset.name): click again to edit" : preset.name,
                            isSelected: isSelected || editor == .preset(id),
                            isEditable: isSelected || editor == .preset(id)
                        ) {
                            if isSelected {
                                toggle(.preset(id))
                            } else {
                                headphones.setEqualizer(preset.equalizer)
                            }
                        }
                    }
                case .add:
                    presetButton("+", help: "Save the bands as a preset", isSelected: editor == .new) {
                        toggle(.new)
                    }
                }
            }
            if let editor {
                PresetEditor(
                    preset: editingPreset(editor),
                    equalizer: equalizer,
                    done: { toggle(nil) }
                )
                .id(editor == .new ? nil : editingPreset(editor)?.id)
                .transition(.unroll)
            }
        }
        .onChange(of: showsAll) {
            if !showsAll { toggle(nil) }
        }
    }

    private func editingPreset(_ editor: Editor) -> CustomPresets.Preset? {
        guard case .preset(let id) = editor else { return nil }
        return custom.presets.first { $0.id == id }
    }

    private func toggle(_ newEditor: Editor?) {
        withAnimation(.snappy) { editor = editor == newEditor ? nil : newEditor }
    }

    private func presetButton(
        _ title: String, help: String, isSelected: Bool, isEditable: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            PresetLabel(title: title, isSelected: isSelected, isEditable: isEditable)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Saves the bands as they are: as a new preset of the wearer's, or as
/// one of theirs, renamed, which it can also delete.
private struct PresetEditor: View {
    @Environment(CustomPresets.self) private var custom
    /// The preset to change; none for a new one.
    let preset: CustomPresets.Preset?
    let equalizer: Equalizer
    let done: () -> Void
    @State private var name = ""
    @FocusState private var isFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }

    /// Why the bands can't be saved, if they can't.
    private var savedAlready: String? {
        if let bose = equalizer.preset { return "These are \(bose.title)'s values." }
        if let other = custom.preset(for: equalizer), other.id != preset?.id { return "Saved already as \(other.name)." }
        return nil
    }

    private var isUnchanged: Bool {
        guard let preset else { return false }
        return trimmedName == preset.name && preset.equalizer == equalizer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                TextField("Preset Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                    .onChange(of: name) { name = String(name.prefix(CustomPresets.maxNameLength)) }
                    .onSubmit(save)
                if let preset {
                    Button("Delete") {
                        custom.delete(preset)
                        done()
                    }
                }
                Button("Save", action: save)
                    .disabled(trimmedName.isEmpty || savedAlready != nil || isUnchanged)
            }
            .controlSize(.small)
            Text(savedAlready ?? "Saves bass \(equalizer.bass), mid \(equalizer.mid), treble \(equalizer.treble).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear {
            name = preset?.name ?? ""
            isFocused = true
        }
        .onExitCommand(perform: done)
    }

    private func save() {
        guard !trimmedName.isEmpty, savedAlready == nil, !isUnchanged else { return }
        if let preset {
            custom.update(preset, name: trimmedName, equalizer)
        } else {
            custom.add(trimmedName, equalizer)
        }
        done()
    }
}

/// Sends each whole step as the knob passes it.
private struct EqualizerSlider: View {
    let band: Equalizer.Band
    let value: Int
    let commit: (Int) -> Void
    /// The value under the knob while the wearer drags, shown as it changes.
    @State private var dragged: Int?

    var body: some View {
        HStack {
            Text(label).frame(width: 52, alignment: .leading)
            GlidingSlider(
                value: Double(value),
                range: Double(Equalizer.range.lowerBound)...Double(Equalizer.range.upperBound),
                wholeNumbers: true,
                onChange: { newValue in
                    // Sent as it changes, so the change is heard while dragging.
                    if dragged != Int(newValue) {
                        dragged = Int(newValue)
                        commit(Int(newValue))
                    }
                },
                onCommit: {
                    dragged = nil
                    if Int($0) != value { commit(Int($0)) }
                }
            )
            .controlSize(.small)
            Text(shown, format: .number.sign(strategy: .always(includingZero: false)))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(shown)))
                .animation(.snappy, value: shown)
                .frame(width: 28, alignment: .trailing)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var shown: Int { dragged ?? value }

    private var label: LocalizedStringKey {
        switch band {
        case .bass: "Bass"
        case .mid: "Mid"
        case .treble: "Treble"
        }
    }
}

struct HeadphoneSettingsView: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let isOn = headphones.multipoint {
                SettingToggle("Connect to two devices", isOn: isOn, set: { headphones.setMultipoint($0) })
            }
            if let isOn = headphones.autoPlayPause {
                SettingToggle("Pause when taken off", isOn: isOn, set: { headphones.setAutoPlayPause($0) })
            }
            if let isOn = headphones.autoAnswer {
                SettingToggle("Answer calls when put on", isOn: isOn, set: { headphones.setAutoAnswer($0) })
            }
            if let prompts = headphones.voicePrompts {
                SettingToggle("Voice prompts", isOn: prompts.isOn, set: { headphones.setVoicePrompts($0) })
            }
            if let level = headphones.sidetone {
                PanelRow("Hear yourself on calls") {
                    Picker("Hear yourself on calls", selection: Binding(get: { level }, set: { headphones.setSidetone($0) })) {
                        Text("Off").tag(Sidetone.Level.off)
                        Text("Low").tag(Sidetone.Level.low)
                        Text("Medium").tag(Sidetone.Level.medium)
                        Text("High").tag(Sidetone.Level.high)
                    }
                }
            }
            if let shortcut = headphones.shortcut {
                PanelRow("Shortcut button") {
                    Picker("Shortcut button", selection: Binding(get: { shortcut.actionID }, set: { id in
                        if let action = ShortcutButton.Action(rawValue: id) { headphones.setShortcut(action) }
                    })) {
                        ForEach(shortcut.supportedActions, id: \.rawValue) { action in
                            Text(action.title).tag(action.rawValue)
                        }
                    }
                }
            }
        }
        .pickerStyle(.menu)
        .controlSize(.small)
        .font(.callout.weight(.regular))
    }
}

private struct SettingToggle: View {
    let title: LocalizedStringKey
    let isOn: Bool
    let set: @MainActor (Bool) -> Void

    init(_ title: LocalizedStringKey, isOn: Bool, set: @escaping @MainActor (Bool) -> Void) {
        self.title = title
        self.isOn = isOn
        self.set = set
    }

    var body: some View {
        PanelRow(title) {
            Toggle(title, isOn: Binding(get: { isOn }, set: { set($0) }))
                .toggleStyle(.switch)
        }
    }
}

struct DevicesView: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(headphones.devices) { device in
                HStack {
                    Image(systemName: device.isConnected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(device.isConnected ? Color.accentColor : .secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(device.name).lineLimit(1)
                        if device.isSelf {
                            Text("This Mac").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if !device.isSelf {
                        Button(device.isConnected ? "Disconnect" : "Connect") {
                            if device.isConnected {
                                headphones.disconnectDevice(device)
                            } else {
                                headphones.connectDevice(device)
                            }
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .font(.callout.weight(.regular))
    }
}

extension ShortcutButton.Action {
    var title: LocalizedStringKey {
        switch self {
        case .voiceAssistant: "Voice assistant"
        case .batteryLevel: "Battery level"
        case .disabled: "Off"
        case .spotifyTap: "Spotify Tap"
        case .immersiveAudio: "Immersive Audio"
        case .playPause: "Play/Pause"
        case .switchDevice: "Switch device"
        case .noiseCancellingCycle: "Change mode"
        case .modesCarousel: "Cycle modes"
        case .trackForward: "Next track"
        case .trackBack: "Previous track"
        case .notConfigured: "Not set"
        case .increaseNoiseCancelling: "More noise cancelling"
        case .decreaseNoiseCancelling: "Less noise cancelling"
        case .toggleWakeWord: "Wake word"
        case .conversationMode: "Conversation mode"
        case .fetchNotifications: "Read notifications"
        case .windMode: "Wind Block"
        case .clientInteraction: "App action"
        case .lineInSwitch: "Line in"
        case .linking: "Linking"
        }
    }
}
