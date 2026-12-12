import Foundation

/// Plays, pauses and skips the video or audio in a browser tab, by running
/// JavaScript in it through AppleScript.
///
/// macOS sends Now Playing commands only to the app that played last, so a
/// YouTube tab can't be paused that way once Spotify has played. The browser
/// can do it, once "Allow JavaScript from Apple Events" is on in its
/// Developer menu.
enum BrowserControl {
    enum Failure: Error, Equatable {
        /// The browser's "Allow JavaScript from Apple Events" is off.
        case javaScriptOff
        /// This app isn't allowed to control the browser (Automation).
        case notAllowed
        case noMedia
    }

    /// Browsers whose AppleScript can run JavaScript in a tab.
    static func supports(_ bundleIdentifier: String) -> Bool {
        dialect(for: bundleIdentifier) != nil
    }

    /// Sends a command to the tab playing `title`, or else the tab playing
    /// anything, or else one with paused media.
    static func send(_ command: PlayerCommand, to bundleIdentifier: String, title: String) async throws(Failure) {
        guard let dialect = dialect(for: bundleIdentifier) else { throw .noMedia }
        let script = script(for: command, in: bundleIdentifier, dialect: dialect, title: title)
        let result: Result<String, Failure> = await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: run(script)) }
        }
        let output = try result.get()
        if output != "done" { throw .noMedia }
    }

    /// The titles of the browser's open tabs, or nil when they can't be read
    /// (the browser isn't running, or this app may not control it).
    static func tabTitles(of bundleIdentifier: String) async -> [String]? {
        guard let dialect = dialect(for: bundleIdentifier) else { return nil }
        let property = dialect == .safari ? "name" : "title"
        // Asks only a running browser, so as not to open it.
        let script = """
            if application id "\(bundleIdentifier)" is not running then return ""
            tell application id "\(bundleIdentifier)"
                set titles to ""
                repeat with w in windows
                    repeat with t in tabs of w
                        set titles to titles & (\(property) of t) & linefeed
                    end repeat
                end repeat
                return titles
            end tell
            """
        let result: Result<String, Failure> = await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: run(script)) }
        }
        guard case let .success(output) = result else { return nil }
        return output.split(separator: "\n").map(String.init)
    }

    // MARK: Scripts

    private enum Dialect {
        /// Chrome and browsers built on Chromium: `execute tab javascript`.
        case chromium
        /// Safari: `do JavaScript … in tab`.
        case safari
    }

    private static func dialect(for bundleIdentifier: String) -> Dialect? {
        switch bundleIdentifier {
        case "com.google.Chrome", "com.google.Chrome.beta", "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi":
            .chromium
        case "com.apple.Safari", "com.apple.SafariTechnologyPreview":
            .safari
        default:
            nil
        }
    }

    /// Says whether the tab has media, and whether it's playing.
    private static let probe = """
        (() => { const m = [...document.querySelectorAll('video, audio')].filter(e => e.readyState > 0); \
        return m.length == 0 ? '' : (m.some(e => !e.paused) ? 'playing' : 'paused'); })()
        """

    /// Acts on the tab's media. YouTube's own buttons move through a playlist.
    private static func action(_ command: PlayerCommand) -> String {
        let media = "const m = [...document.querySelectorAll('video, audio')].filter(e => e.readyState > 0); "
            + "const e = m.find(e => !e.paused) || m[0]; if (!e) return 'none';"
        let body = switch command {
        case .playPause:
            "e.paused ? e.play() : e.pause();"
        case .next:
            "const b = document.querySelector('.ytp-next-button'); "
                + "if (b && b.offsetParent) b.click(); else e.currentTime = Math.min(e.duration || 0, e.currentTime + 10);"
        case .previous:
            "const b = document.querySelector('.ytp-prev-button'); "
                + "if (b && b.offsetParent && e.currentTime < 3) b.click(); else e.currentTime = 0;"
        }
        return "(() => { \(media) \(body) return 'done'; })()"
    }

    private static func script(for command: PlayerCommand, in bundleIdentifier: String, dialect: Dialect, title: String) -> String {
        func run(_ javaScript: String, in tab: String) -> String {
            let quoted = appleScriptString(javaScript)
            return switch dialect {
            case .chromium: "execute \(tab) javascript \(quoted)"
            case .safari: "do JavaScript \(quoted) in \(tab)"
            }
        }
        let titleProperty = dialect == .safari ? "name" : "title"
        return """
            tell application id "\(bundleIdentifier)"
                set wanted to \(appleScriptString(title))
                set matching to missing value
                set playing to missing value
                set paused to missing value
                repeat with w in windows
                    repeat with t in tabs of w
                        set state to \(run(probe, in: "t"))
                        if state is "playing" or state is "paused" then
                            if wanted is not "" and (\(titleProperty) of t) contains wanted then set matching to contents of t
                            if state is "playing" and playing is missing value then set playing to contents of t
                            if paused is missing value then set paused to contents of t
                        end if
                    end repeat
                end repeat
                set target to matching
                if target is missing value then set target to playing
                if target is missing value then set target to paused
                if target is missing value then return "none"
                return \(run(action(command), in: "target"))
            end tell
            """
    }

    private static func appleScriptString(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: Running

    /// One script at a time, off the main thread: a browser with many tabs
    /// takes a moment to go through them.
    private static let queue = DispatchQueue(label: "io.github.ultrabar.browser-control")

    private static func run(_ source: String) -> Result<String, Failure> {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        guard let error else { return .success(result?.stringValue ?? "") }
        let number = error[NSAppleScript.errorNumber] as? Int
        let message = error[NSAppleScript.errorMessage] as? String ?? ""
        if number == -1743 { return .failure(.notAllowed) }
        // Chrome answers 12, saying JavaScript through AppleScript is turned
        // off. Safari has no number of its own for it, only a message saying
        // "Allow JavaScript from Apple Events" must be on, in the system's
        // language; English and Korean are recognized.
        if number == 12 || ["javascript", "자바스크립트"].contains(where: message.localizedCaseInsensitiveContains) {
            return .failure(.javaScriptOff)
        }
        Log.nowPlaying.error("Browser script failed: \(message, privacy: .public) (\(number ?? 0))")
        return .failure(.noMedia)
    }
}
