import BMAP
import SwiftUI

/// Buttons for the listening modes, like Control Center's toggles, and one
/// to make a new mode.
struct ModePicker: View {
    @Environment(HeadphoneController.self) private var headphones
    @State private var choosesName = false
    @State private var showsAllModes = false

    private enum Slot: Hashable {
        case mode(UInt8)
        case new
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            modes
            if choosesName {
                NewModeNames { name in
                    withAnimation(.snappy) { choosesName = false }
                    headphones.createMode(named: name)
                } cancel: {
                    withAnimation(.snappy) { choosesName = false }
                }
                // Unrolls downward from under the mode buttons, never over them.
                .transition(.unroll)
            }
        }
        // The panel opens with the list and the later rows folded, as its
        // sections are.
        .onDisappear {
            choosesName = false
            showsAllModes = false
        }
        .onChange(of: showsAllModes) {
            if !showsAllModes { withAnimation(.snappy) { choosesName = false } }
        }
    }

    private var slots: [Slot] {
        headphones.modes.map { .mode($0.index) }
            + (headphones.modes.count < Int(ModeConfig.slotCount) ? [.new] : [])
    }

    private var modes: some View {
        FoldingGrid(
            ids: slots,
            selected: headphones.currentModeIndex.map(Slot.mode),
            isExpanded: $showsAllModes
        ) { slot in
            switch slot {
            case .mode(let index):
                if let mode = headphones.modes.first(where: { $0.index == index }) {
                    ModeButton(
                        title: mode.displayName,
                        symbol: symbol(for: mode),
                        isSelected: index == headphones.currentModeIndex
                    ) {
                        if index == headphones.currentModeIndex {
                            withAnimation(.snappy) { headphones.showsModeSettings.toggle() }
                        } else {
                            headphones.selectMode(index)
                        }
                    }
                }
            case .new:
                ModeButton(title: "New", symbol: "plus", isSelected: choosesName) {
                    withAnimation(.snappy) { choosesName.toggle() }
                }
                .help("Make a mode like the one in use")
            }
        }
    }

    private func symbol(for mode: ModeConfig) -> String {
        if mode.isPreset {
            switch mode.index {
            case 0: return "speaker.slash.fill"
            case 1: return "ear"
            case 3 where mode.displayName == "Cinema": return "film.fill"
            default: return "dot.radiowaves.left.and.right"
            }
        }
        return mode.modeName?.symbol ?? "slider.horizontal.3"
    }
}

private struct ModeButton: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .background(isSelected ? Color.accentColor : Color.primary.opacity(0.1), in: Circle())
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Bose's names for a new mode, the ones no mode has yet, as in Bose's app.
private struct NewModeNames: View {
    @Environment(HeadphoneController.self) private var headphones
    let choose: (ModeName) -> Void
    let cancel: () -> Void
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("New Mode").font(.headline)
                Spacer()
                Button("Cancel", action: cancel).controlSize(.small)
            }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(headphones.unusedModeNames) { name in
                        Button { choose(name) } label: {
                            Label(name.title, systemImage: name.symbol)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            // The panel sizes itself to its content, and a scroll view has
            // none of its own, so it's given a height.
            .frame(height: min(132, CGFloat((headphones.unusedModeNames.count + 2) / 3) * 28))
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// The mode in use's settings, under the mode buttons. Opens with a second
/// click on the mode in use.
struct ModeSettingsSection: View {
    @Environment(HeadphoneController.self) private var headphones

    var body: some View {
        if let mode = headphones.currentMode {
            @Bindable var headphones = headphones
            DisclosureGroup(isExpanded: $headphones.showsModeSettings) {
                ModeEditor(mode: mode).padding(.top, 6)
            } label: {
                Text("Mode Settings")
            }
            .disclosureGroupStyle(.panelSection)
            .font(.subheadline.weight(.semibold))
        }
    }
}

/// Changes one of the wearer's modes: its name, noise cancelling, Immersive
/// Audio and Wind Block.
struct ModeEditor: View {
    @Environment(HeadphoneController.self) private var headphones
    let mode: ModeConfig
    /// The noise cancelling under the knob while the wearer drags.
    @State private var draggedCancelling: Int?

    /// Noise cancelling from 0, the least, to 10, the most, as shown.
    private var cancelling: Int { draggedCancelling ?? 10 - mode.noiseCancellingLevel }
    @State private var confirmsDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if mode.isPreset {
                Label("Bose's own modes can't be changed. Make a new mode with + to set your own.", systemImage: "lock.fill")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            controls
                // Bose's modes show the same controls, dimmed.
                .disabled(mode.isPreset)
        }
        .controlSize(.small)
        .font(.callout.weight(.regular))
        .onChange(of: mode.index) { _, _ in confirmsDelete = false }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Names come from Bose's list, so Bose's app shows the same one.
            PanelRow("Name") {
                Picker("Name", selection: Binding(
                    get: { mode.modeName },
                    set: { if let name = $0 { headphones.updateMode(mode, name: name) } }
                )) {
                    if mode.modeName == nil {
                        Text(mode.displayName).tag(ModeName?.none)
                    }
                    ForEach(ModeName.all) { name in
                        Text(name.title).tag(Optional(name))
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Noise cancelling")
                    Spacer()
                    Text(cancelling, format: .number)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(cancelling)))
                        .animation(.snappy, value: cancelling)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    Image(systemName: "ear").foregroundStyle(.secondary).help("More outside sound")
                    // The headphones count 0 as the most cancelling; the
                    // slider puts more cancelling to the right.
                    GlidingSlider(
                        value: Double(10 - mode.noiseCancellingLevel),
                        range: 0...10,
                        wholeNumbers: true,
                        onChange: { draggedCancelling = Int($0) },
                        onCommit: {
                            draggedCancelling = nil
                            headphones.updateMode(mode, noiseCancellingLevel: 10 - Int($0))
                        }
                    )
                    .controlSize(.small)
                    .accessibilityLabel("Noise cancelling")
                    Image(systemName: "speaker.slash").foregroundStyle(.secondary).help("More cancelling")
                }
            }
            PanelRow("Immersive Audio") {
                Picker("Immersive Audio", selection: Binding(
                    get: { mode.immersiveAudio ?? .off },
                    set: { headphones.updateMode(mode, immersiveAudio: $0) }
                )) {
                    Text("Off").tag(ModeConfig.ImmersiveAudio.off)
                    Text("Still").tag(ModeConfig.ImmersiveAudio.still)
                    Text("Motion").tag(ModeConfig.ImmersiveAudio.motion)
                }
                .pickerStyle(.segmented)
            }
            PanelRow("Wind Block") {
                Toggle("Wind Block", isOn: Binding(
                    get: { mode.windBlock },
                    set: { headphones.updateMode(mode, windBlock: $0) }
                ))
                .toggleStyle(.switch)
            }
            PanelRow("On the headphones' button") {
                Toggle("On the headphones' button", isOn: Binding(
                    get: { mode.isFavorite },
                    set: { headphones.setFavorite(mode, $0) }
                ))
                .toggleStyle(.switch)
            }
            .help("Whether the button on the headphones switches to this mode")
            // Confirmed in place: a dialog would take focus and close the panel.
            if confirmsDelete {
                HStack {
                    Text("Delete \(mode.displayName)?")
                    Spacer()
                    Button("Cancel") { confirmsDelete = false }
                    Button("Delete", role: .destructive) {
                        confirmsDelete = false
                        headphones.deleteMode(mode)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            } else {
                Button("Delete Mode…", role: .destructive) { confirmsDelete = true }
            }
        }
    }
}

extension ModeName {
    /// A picture for each of Bose's names, shown on the mode's button.
    var symbol: String {
        switch title {
        case "Commute": "tram.fill"
        case "Outdoor": "tree.fill"
        case "Workout": "figure.strengthtraining.traditional"
        case "Home": "house.fill"
        case "Work": "briefcase.fill"
        case "Music": "music.note"
        case "Focus": "scope"
        case "Relax": "cup.and.saucer.fill"
        case "Flight": "airplane"
        case "Airport": "airplane.departure"
        case "Driving": "car.fill"
        case "Training": "dumbbell.fill"
        case "Gym": "figure.cross.training"
        case "Run": "figure.run"
        case "Walk": "figure.walk"
        case "Hike": "figure.hiking"
        case "Talk": "bubble.left.and.bubble.right.fill"
        case "Call": "phone.fill"
        case "Whisper": "mouth.fill"
        case "Hearing": "hearingdevice.ear"
        case "Learn": "graduationcap.fill"
        case "Podcast": "mic.fill"
        case "Audiobook": "books.vertical.fill"
        case "Calm": "leaf.fill"
        case "Sleep": "moon.zzz.fill"
        case "Meditate": "figure.mind.and.body"
        case "Yoga": "figure.yoga"
        case "Stereo": "hifispeaker.2.fill"
        case "Cinema": "film.fill"
        default: "slider.horizontal.3"
        }
    }
}
