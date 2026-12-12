import SwiftUI

/// The panel that opens from the menu bar.
struct PanelView: View {
    @Environment(HeadphoneController.self) private var headphones
    @Environment(MusicAppPlayer.self) private var musicApp
    @Environment(SystemNowPlaying.self) private var systemNowPlaying
    /// Whether the contents have settled in after the panel opened.
    @State private var isShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The headphones first, then the Mac: its sound and what's playing.
            HeadphoneHeader()
            if headphones.status == .connected {
                ModePicker()
                VStack(alignment: .leading, spacing: 8) {
                    ModeSettingsSection()
                    HeadphoneDetails()
                }
            }
            Divider()
            VolumeRow()
            ForEach(otherSources) { source in
                SystemPlayerCard(source: source)
            }
            if musicApp.app != nil {
                MusicAppCard()
            }
            Divider()
            PanelFooter()
        }
        .padding(14)
        .frame(width: 320)
        // Opening, the contents are revealed from the top down, as the Wi-Fi
        // panel's are, on a spring rather than at an even speed. The window
        // keeps its size: resizing it while it opens makes it flicker.
        // Closing, the window fades out.
        .mask(alignment: .top) {
            Rectangle().scaleEffect(x: 1, y: isShown ? 1 : 0, anchor: .top)
        }
        .opacity(isShown ? 1 : 0.4)
        .background(PanelWindowEvents(
            onShow: { withAnimation(.smooth(duration: 0.4)) { isShown = true } },
            onHide: { isShown = false }
        ))
        .onAppear {
            headphones.startWatching()
            systemNowPlaying.setPanelVisible(true)
            musicApp.update()
        }
        .onDisappear {
            headphones.stopWatching()
            systemNowPlaying.setPanelVisible(false)
        }
    }

    /// What other apps are playing, such as a video in a browser. The
    /// music app has its own card.
    private var otherSources: [SystemNowPlaying.Source] {
        systemNowPlaying.sources.filter { $0.bundleIdentifier != musicApp.app?.bundleIdentifier }
    }
}

/// A section title, as in Control Center.
struct SectionTitle: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

struct PanelFooter: View {
    @Environment(HeadphoneController.self) private var headphones
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error = headphones.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .task(id: error) {
                        try? await Task.sleep(for: .seconds(5))
                        headphones.lastError = nil
                    }
            }
            HStack {
                Button("Settings…") {
                    NSApp.activate()
                    openSettings()
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
    }
}

/// Tells when the panel's window comes on screen and leaves it, and gives the
/// window the system's fade as it opens and closes.
private struct PanelWindowEvents: NSViewRepresentable {
    let onShow: () -> Void
    let onHide: () -> Void

    func makeNSView(context: Context) -> EventView {
        EventView()
    }

    func updateNSView(_ view: EventView, context: Context) {
        view.onShow = onShow
        view.onHide = onHide
    }

    final class EventView: NSView {
        var onShow: () -> Void = {}
        var onHide: () -> Void = {}
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            window.animationBehavior = .utilityWindow
            let center = NotificationCenter.default
            observers.append(center.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    if window.occlusionState.contains(.visible) {
                        self.placeUnderIcon()
                        self.onShow()
                    } else {
                        self.onHide()
                    }
                }
            })
            // The menu bar places the panel centered under its icon; it's
            // placed with its left edge at the icon's instead.
            for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.placeUnderIcon() }
                })
            }
            placeUnderIcon()
            if window.occlusionState.contains(.visible) {
                DispatchQueue.main.async { self.onShow() }
            }
        }


        /// Lines the panel's left edge up with the menu bar icon's, or, when
        /// the icon is too far right for that, puts it flush with the screen's
        /// right edge.
        private func placeUnderIcon() {
            guard let window, let screen = window.screen ?? NSScreen.main else { return }
            let bounds = screen.visibleFrame
            let icon = NSApp.windows.first {
                $0 !== window && NSStringFromClass(type(of: $0)).contains("StatusBarWindow") && $0.screen == screen
            }?.frame
            let rightmost = bounds.maxX - window.frame.width
            let x = max(bounds.minX, min(icon?.minX ?? rightmost, rightmost))
            guard abs(window.frame.minX - x) >= 0.5 else { return }
            window.setFrameOrigin(NSPoint(x: x, y: window.frame.minY))
        }
    }
}

