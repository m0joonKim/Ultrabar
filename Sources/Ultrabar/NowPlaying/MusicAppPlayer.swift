import AppKit
import Observation

/// The music app the wearer picked: what it's playing, and its controls.
///
/// Playback changes arrive through the app's distributed notifications; the
/// app is asked directly only when it starts and for artwork. It's never
/// launched just to be asked.
@MainActor
@Observable
final class MusicAppPlayer {
    private(set) var app: MusicApp?
    private(set) var isRunning = false
    private(set) var state: PlaybackState = .stopped
    private(set) var track: Track?
    /// Set when macOS refused to let this app control the music app.
    private(set) var needsPermission = false

    @ObservationIgnored private var playbackObserver: NSObjectProtocol?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var updating: Task<Void, Never>?

    func show(_ app: MusicApp?) {
        guard app != self.app else { return }
        stopObserving()
        self.app = app
        track = nil
        state = .stopped
        guard let app else { return }
        observe(app)
        update()
    }

    func send(_ command: PlayerCommand) {
        guard let app else { return }
        guard isRunning else {
            // Playing from a closed app opens it, as the media keys do.
            if command == .playPause { launch() }
            return
        }
        let script = app.commandScript(command)
        Task {
            await record(Self.run(script))
            update()
        }
    }

    func launch() {
        guard let app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Reads the state and track from the app, if it's running. The app is
    /// asked off the main thread, so that a busy app can't hold up the panel.
    func update() {
        guard let app else { return }
        isRunning = app.isRunning
        updating?.cancel()
        guard isRunning else {
            state = .stopped
            track = nil
            return
        }
        let previous = track
        updating = Task {
            let status = await Self.run(app.statusScript)
            guard !Task.isCancelled, app == self.app else { return }
            record(status)
            let fields = status.fields
            guard fields.count >= 5 else {
                state = .stopped
                track = nil
                return
            }
            let newState: PlaybackState = switch fields[0] {
            case "playing": .playing
            case "paused": .paused
            default: .stopped
            }
            guard newState != .stopped else {
                state = .stopped
                track = nil
                return
            }
            // Keep the artwork while the track is the same.
            let sameTrack = previous?.title == fields[1] && previous?.artist == fields[2]
            var artwork = sameTrack ? previous?.artwork : nil
            if artwork == nil {
                if !fields[4].isEmpty, let url = URL(string: fields[4]) {
                    artwork = .url(url)
                } else if let script = app.artworkDataScript, let data = await Self.run(script).data, !data.isEmpty {
                    artwork = .image(data)
                }
            }
            guard !Task.isCancelled, app == self.app else { return }
            state = newState
            track = Track(title: fields[1], artist: fields[2], album: fields[3], artwork: artwork)
        }
    }

    // MARK: -

    private func observe(_ app: MusicApp) {
        playbackObserver = DistributedNotificationCenter.default().addObserver(
            forName: app.playbackNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspaceObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                let launched = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard launched?.bundleIdentifier == app.bundleIdentifier else { return }
                MainActor.assumeIsolated { self?.update() }
            })
        }
    }

    private func stopObserving() {
        updating?.cancel()
        if let playbackObserver { DistributedNotificationCenter.default().removeObserver(playbackObserver) }
        playbackObserver = nil
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers.removeAll()
    }

    private func record(_ result: ScriptResult) {
        needsPermission = result.isDenied
    }

    /// What a script returned, taken apart on the queue it ran on.
    private struct ScriptResult: Sendable {
        /// The items of a list result, as text.
        var fields: [String] = []
        var data: Data?
        /// -1743: the wearer hasn't allowed this app to control the music app.
        var isDenied = false
    }

    private nonisolated static let scripts = DispatchQueue(label: "io.github.ultrabar.music-app")

    private nonisolated static func run(_ source: String) async -> ScriptResult {
        await withCheckedContinuation { continuation in
            scripts.async {
                var error: NSDictionary?
                let descriptor = NSAppleScript(source: source)?.executeAndReturnError(&error)
                var result = ScriptResult()
                result.isDenied = (error?[NSAppleScript.errorNumber] as? Int) == -1743
                if error == nil, let descriptor {
                    if descriptor.numberOfItems > 0 {
                        result.fields = (1...descriptor.numberOfItems).map { descriptor.atIndex($0)?.stringValue ?? "" }
                    }
                    result.data = descriptor.data
                }
                continuation.resume(returning: result)
            }
        }
    }
}
