import AppKit

/// A music app the panel can show and control, through its AppleScript
/// dictionary and the notifications it posts when playback changes.
enum MusicApp: String, CaseIterable, Identifiable {
    case appleMusic
    case spotify

    var id: String { rawValue }

    var name: String {
        switch self {
        case .appleMusic: "Music"
        case .spotify: "Spotify"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    /// Posted to the distributed notification center with the new state and track.
    var playbackNotification: Notification.Name {
        switch self {
        case .appleMusic: Notification.Name("com.apple.Music.playerInfo")
        case .spotify: Notification.Name("com.spotify.client.PlaybackStateChanged")
        }
    }

    var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    var icon: NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier).map {
            NSWorkspace.shared.icon(forFile: $0.path)
        }
    }

    /// Returns `{state, title, artist, album, artwork URL}`.
    var statusScript: String {
        let artwork = self == .spotify ? "artwork url of t" : "\"\""
        return """
            tell application id "\(bundleIdentifier)"
                set s to player state as string
                if s is "stopped" then return {s, "", "", "", ""}
                set t to current track
                return {s, name of t, artist of t, album of t, \(artwork)}
            end tell
            """
    }

    /// Music hands out the artwork itself rather than a URL.
    var artworkDataScript: String? {
        guard self == .appleMusic else { return nil }
        return """
            tell application id "\(bundleIdentifier)"
                return raw data of artwork 1 of current track
            end tell
            """
    }

    func commandScript(_ command: PlayerCommand) -> String {
        let verb = switch command {
        case .playPause: "playpause"
        case .next: "next track"
        case .previous: "previous track"
        }
        return "tell application id \"\(bundleIdentifier)\" to \(verb)"
    }
}

enum PlayerCommand {
    case playPause
    case next
    case previous
}
