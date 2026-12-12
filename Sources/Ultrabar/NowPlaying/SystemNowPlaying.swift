import AppKit
import Observation
import os

/// What's playing anywhere on the Mac (a video in a browser, a podcast app,
/// …) as Control Center's Now Playing shows it.
///
/// The private MediaRemote framework knows, but since macOS 15.4 it answers
/// only Apple's own programs. So the app asks through one of them, the system
/// perl, which loads MediaRemoteAdapter.dylib from the app's resources (see
/// Adapter/MediaRemoteAdapter.m) and writes a JSON line at every change.
@MainActor
@Observable
final class SystemNowPlaying {
    /// An app with something to play.
    struct Source: Identifiable, Equatable {
        let bundleIdentifier: String
        let track: Track
        let isPlaying: Bool
        /// Whether commands reach it: MediaRemote sends them only to the
        /// app it considers active.
        let isActive: Bool

        var id: String { bundleIdentifier }

        /// Whether the panel can control it: through MediaRemote while it's
        /// active, or else directly, through the browser it plays in or the
        /// music app's AppleScript commands.
        var isControllable: Bool {
            isActive || BrowserControl.supports(bundleIdentifier) || musicApp != nil
        }

        var musicApp: MusicApp? {
            MusicApp.allCases.first { $0.bundleIdentifier == bundleIdentifier }
        }

        var appName: String {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
                .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
                ?? bundleIdentifier
        }

        var appIcon: NSImage? {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
    }

    /// Every app that has something to play, in the order they first came.
    private(set) var sources: [Source] = []
    /// The apps in the order their cards first appeared.
    private var order: [String] = []
    /// Why the last command to a browser didn't go through, by browser.
    private(set) var browserProblems: [String: BrowserControl.Failure] = [:]

    @ObservationIgnored private var stream: Process?
    @ObservationIgnored private var lastReport: AdapterReport?
    /// Open tab titles by browser. Browsers keep reporting a video for a
    /// while after its tab closes, so a browser's source shows only while a
    /// tab has its title.
    @ObservationIgnored private var tabTitles: [String: [String]] = [:]
    @ObservationIgnored private var checkingTabs: Task<Void, Never>?
    @ObservationIgnored private var appObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var restarts = 0

    func start() {
        if appObservers.isEmpty {
            // MediaRemote lists an app for a while after it quits.
            let center = NSWorkspace.shared.notificationCenter
            appObservers = [NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didLaunchApplicationNotification].map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, let report = self.lastReport else { return }
                        self.apply(report)
                    }
                }
            }
        }
        guard stream == nil, let adapter = Self.adapter else {
            if Self.adapter == nil { Log.nowPlaying.error("MediaRemoteAdapter.dylib isn't in the app") }
            return
        }
        let reader = LineReader { [weak self] line in
            Task { @MainActor in self?.apply(line) }
        }
        let process = Self.perl(adapter, calling: "ultrabar_stream")
        let output = Pipe()
        process.standardOutput = output
        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil } else { reader.append(data) }
        }
        process.terminationHandler = { [weak self] process in
            let status = process.terminationStatus
            Task { @MainActor in self?.streamEnded(status: status) }
        }
        do {
            try process.run()
            stream = process
        } catch {
            Log.nowPlaying.error("Couldn't start perl: \(error.localizedDescription)")
        }
    }

    func send(_ command: PlayerCommand) {
        guard let adapter = Self.adapter else { return }
        let process = Self.perl(adapter, calling: "ultrabar_send")
        process.environment = ["ULTRABAR_COMMAND": String(command.mediaRemoteCode)]
        try? process.run()
    }

    func send(_ command: PlayerCommand, to source: Source) {
        guard !source.isActive else {
            send(command)
            return
        }
        if let app = source.musicApp {
            let script = app.commandScript(command)
            Self.scripts.async { _ = NSAppleScript(source: script)?.executeAndReturnError(nil) }
            return
        }
        Task {
            do throws(BrowserControl.Failure) {
                try await BrowserControl.send(command, to: source.bundleIdentifier, title: source.track.title)
                browserProblems[source.bundleIdentifier] = nil
            } catch {
                browserProblems[source.bundleIdentifier] = error
            }
        }
    }

    /// Runs music apps' AppleScript commands off the main thread.
    private static let scripts = DispatchQueue(label: "io.github.ultrabar.music-app-commands")

    /// Brings an app forward, for a source whose controls don't reach it.
    func open(_ source: Source) {
        NSRunningApplication.runningApplications(withBundleIdentifier: source.bundleIdentifier).first?.activate()
    }

    private func apply(_ report: AdapterReport) {
        restarts = 0
        lastReport = report
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let fresh = report.sources.filter { running.contains($0.app) && hasOpenTab($0) }.map { line in
            Source(
                bundleIdentifier: line.app,
                track: Track(
                    title: line.title,
                    artist: line.artist ?? "",
                    album: line.album ?? "",
                    artwork: line.artwork.flatMap { Data(base64Encoded: $0) }.map(Track.Artwork.image)
                ),
                isPlaying: line.playing ?? false,
                isActive: line.app == report.active
            )
        }
        if report.sources.contains(where: { BrowserControl.supports($0.app) }) { watchTabs() }
        // Tried again from scratch once commands reach it the usual way.
        if let active = report.active, browserProblems[active] != nil { browserProblems[active] = nil }
        // Cards keep their places as apps play and pause, so the one about to
        // be clicked doesn't move; an app showing up for the first time goes
        // last.
        let present = Set(fresh.map(\.bundleIdentifier))
        order.removeAll { !present.contains($0) }
        order += fresh.map(\.bundleIdentifier).filter { !order.contains($0) }
        let sorted = fresh.sorted { (order.firstIndex(of: $0.bundleIdentifier) ?? 0) < (order.firstIndex(of: $1.bundleIdentifier) ?? 0) }
        if sorted != sources { sources = sorted }
    }

    private func hasOpenTab(_ source: AdapterReport.Source) -> Bool {
        guard let titles = tabTitles[source.app] else { return true }
        return titles.contains { $0.localizedCaseInsensitiveContains(source.title) }
    }

    /// Whether the panel is on screen; tabs are read only while it is.
    @ObservationIgnored private var isPanelVisible = false

    /// Starts or stops reading the browsers' tabs with the panel.
    func setPanelVisible(_ visible: Bool) {
        isPanelVisible = visible
        if visible {
            if let lastReport, lastReport.sources.contains(where: { BrowserControl.supports($0.app) }) { watchTabs() }
        } else {
            checkingTabs?.cancel()
            checkingTabs = nil
        }
    }

    /// Reads the browsers' tabs every few seconds while the panel is open
    /// and a browser has a source.
    private func watchTabs() {
        guard isPanelVisible, checkingTabs == nil else { return }
        checkingTabs = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let report = self.lastReport else { break }
                let browsers = Set(report.sources.map(\.app).filter(BrowserControl.supports))
                if browsers.isEmpty { break }
                for browser in browsers {
                    self.tabTitles[browser] = await BrowserControl.tabTitles(of: browser)
                }
                self.tabTitles = self.tabTitles.filter { browsers.contains($0.key) }
                self.apply(report)
                try? await Task.sleep(for: .seconds(3))
            }
            self?.checkingTabs = nil
        }
    }

    /// The stream only ends if perl fails; it's started again, less often
    /// each time it keeps failing.
    private func streamEnded(status: Int32) {
        stream = nil
        Log.nowPlaying.error("Now Playing stream ended (\(status))")
        restarts += 1
        let delay = min(60, 2 << min(restarts, 5))
        Task {
            try? await Task.sleep(for: .seconds(delay))
            start()
        }
    }

    private static let adapter = Bundle.main.url(forResource: "MediaRemoteAdapter", withExtension: "dylib")

    /// Runs one of the adapter's functions in the system perl.
    private static func perl(_ adapter: URL, calling function: String) -> Process {
        let loader = """
            use DynaLoader;
            my $library = DynaLoader::dl_load_file($ARGV[0], 0) || die DynaLoader::dl_error();
            my $symbol = DynaLoader::dl_find_symbol($library, $ARGV[1]) || die "No $ARGV[1]";
            DynaLoader::dl_install_xsub("main::run", $symbol);
            run();
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", loader, adapter.path, function]
        process.standardError = FileHandle.nullDevice
        return process
    }
}

/// One report from the adapter.
private struct AdapterReport: Decodable {
    struct Source: Decodable {
        var app: String
        var title: String
        var artist: String?
        var album: String?
        /// Base64.
        var artwork: String?
        var playing: Bool?
    }

    /// The app MediaRemote's commands go to.
    var active: String?
    var sources: [Source]
}

/// Splits perl's output into lines, on the pipe's queue.
private final class LineReader: @unchecked Sendable {
    private var buffer = Data()
    private let lock = NSLock()
    private let handle: @Sendable (AdapterReport) -> Void

    init(_ handle: @escaping @Sendable (AdapterReport) -> Void) {
        self.handle = handle
    }

    func append(_ data: Data) {
        let lines: [Data] = lock.withLock {
            buffer.append(data)
            var lines: [Data] = []
            while let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                lines.append(buffer[buffer.startIndex..<end])
                buffer.removeSubrange(buffer.startIndex...end)
            }
            return lines
        }
        for line in lines {
            if let decoded = try? JSONDecoder().decode(AdapterReport.self, from: line) { handle(decoded) }
        }
    }
}

private extension PlayerCommand {
    /// MediaRemote's numbers for these commands.
    var mediaRemoteCode: Int {
        switch self {
        case .playPause: 2
        case .next: 4
        case .previous: 5
        }
    }
}
