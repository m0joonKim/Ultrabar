import MacAudio
import SwiftUI

struct VolumeRow: View {
    @Environment(VolumeController.self) private var volume

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                SectionTitle("Sound")
                Spacer(minLength: 8)
                OutputMenu()
            }
            HStack(spacing: 8) {
                Button(action: volume.toggleMute) {
                    Image(systemName: volume.isMuted ? "speaker.slash.fill" : "speaker.fill")
                        .frame(width: 16)
                }
                .buttonStyle(.borderless)
                .help(volume.isMuted ? "Unmute" : "Mute")
                GlidingSlider(value: Double(volume.level), range: 0...1, onChange: { volume.setLevel(Float($0)) })
                    .controlSize(.small)
                    .disabled(!volume.isAdjustable)
                    .accessibilityLabel("Volume")
                Image(systemName: "speaker.wave.3.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }
        }
    }
}

/// The device sound goes to, in a menu of the others, to send it there
/// instead, as the Sound item of Control Center does. A menu floats over the
/// panel, so opening it doesn't move anything.
private struct OutputMenu: View {
    @Environment(VolumeController.self) private var volume

    var body: some View {
        Menu {
            Picker("Output", selection: Binding(
                get: { volume.output?.id },
                set: { id in
                    if let device = volume.outputs.first(where: { $0.id == id }) { volume.setOutput(device) }
                }
            )) {
                ForEach(volume.outputs) { device in
                    Label(device.name, systemImage: symbol(for: device)).tag(Optional(device.id))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(volume.output?.name ?? "No Output")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .controlSize(.small)
        .fixedSize()
        .help("Choose where sound plays")
    }

    private func symbol(for device: OutputDevice) -> String {
        switch device.kind {
        case .builtIn: "laptopcomputer"
        case .bluetooth: "headphones"
        case .display: "display"
        case .airPlay: "airplayaudio"
        case .usb: "cable.connector"
        case .other: "speaker.wave.2"
        }
    }
}

struct SystemPlayerCard: View {
    @Environment(SystemNowPlaying.self) private var player
    let source: SystemNowPlaying.Source

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PlayerCard(
                source: source.appName,
                icon: source.appIcon,
                track: source.track,
                isPlaying: source.isPlaying,
                send: isControllable ? { command in player.send(command, to: source) } : nil,
                open: { player.open(source) }
            )
            if let problem = player.browserProblems[source.bundleIdentifier] {
                Text(message(for: problem))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// A browser whose JavaScript from Apple Events is off can't be reached
    /// once another app has played; the card then offers to show it instead.
    private var isControllable: Bool {
        source.isActive || (source.isControllable && player.browserProblems[source.bundleIdentifier] != .javaScriptOff)
    }

    private func message(for problem: BrowserControl.Failure) -> LocalizedStringKey {
        switch problem {
        case .javaScriptOff:
            source.bundleIdentifier.contains("Safari")
                ? "To control it from here, turn on Develop › Developer Settings › Allow JavaScript from Apple Events in Safari."
                : "To control it from here, turn on View › Developer › Allow JavaScript from Apple Events in \(source.appName)."
        case .notAllowed:
            "Allow Ultrabar to control \(source.appName) in System Settings › Privacy & Security › Automation."
        case .noMedia:
            "Couldn't find the video in \(source.appName)."
        }
    }
}

struct MusicAppCard: View {
    @Environment(MusicAppPlayer.self) private var player

    var body: some View {
        if let app = player.app {
            if let track = player.track {
                PlayerCard(source: app.name, icon: app.icon, track: track, isPlaying: player.state == .playing, send: { command in player.send(command) })
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    SourceTitle(name: app.name, icon: app.icon)
                    HStack {
                        Text(message(for: app)).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button(player.isRunning ? "Play" : "Open") {
                            player.isRunning ? player.send(.playPause) : player.launch()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func message(for app: MusicApp) -> LocalizedStringKey {
        if player.needsPermission { return "Allow control in System Settings › Privacy & Security › Automation" }
        return player.isRunning ? "Not playing" : "\(app.name) isn't open"
    }
}

/// A player: artwork, track and transport controls.
struct PlayerCard: View {
    let source: String
    let icon: NSImage?
    let track: Track
    let isPlaying: Bool
    /// Nil when the player can't be controlled from here.
    let send: ((PlayerCommand) -> Void)?
    var open: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SourceTitle(name: source, icon: icon)
            HStack(spacing: 10) {
                ArtworkView(artwork: track.artwork)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(.callout.weight(.medium)).lineLimit(1)
                    Text(track.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if send != nil {
                    HStack(spacing: 2) {
                        control("backward.fill", "Previous", .previous)
                        control(isPlaying ? "pause.fill" : "play.fill", isPlaying ? "Pause" : "Play", .playPause)
                            .font(.title3)
                        control("forward.fill", "Next", .next)
                    }
                } else if let open {
                    Button("Show", action: open)
                        .controlSize(.small)
                        .help("Its controls are in \(source)")
                }
            }
        }
    }

    private func control(_ symbol: String, _ label: LocalizedStringKey, _ command: PlayerCommand) -> some View {
        Button { send?(command) } label: {
            Image(systemName: symbol).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}

private struct SourceTitle: View {
    let name: String
    let icon: NSImage?

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(nsImage: icon).resizable().frame(width: 14, height: 14)
            }
            SectionTitle(LocalizedStringKey(name))
        }
    }
}

private struct ArtworkView: View {
    let artwork: Track.Artwork?

    var body: some View {
        Group {
            switch artwork {
            case let .image(data):
                if let image = NSImage(data: data) {
                    Image(nsImage: image).resizable()
                } else {
                    placeholder
                }
            case let .url(url):
                AsyncImage(url: url) { $0.resizable() } placeholder: { placeholder }
            case nil:
                placeholder
            }
        }
        .aspectRatio(contentMode: .fill)
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(.quaternary)
            .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
    }
}
