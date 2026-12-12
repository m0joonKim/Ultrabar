import SwiftUI

/// A slider that glides to a value set elsewhere (Bose's app, the volume
/// keys) with a spring, as SwiftUI's own animations do, instead of jumping.
struct GlidingSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    /// Dragging lands on whole numbers.
    var wholeNumbers = false
    /// Called as the wearer drags.
    var onChange: ((Double) -> Void)?
    /// Called when the wearer lets go.
    var onCommit: ((Double) -> Void)?

    /// The value while the wearer drags.
    @State private var draft: Double?
    /// Where the knob is drawn. It trails `value`: were the slider drawn at a
    /// new value before gliding there, the knob would jump, then glide.
    @State private var shown: Double?
    @State private var animation: Task<Void, Never>?
    /// When the panel last came on screen.
    @State private var window = WindowShowing()

    var body: some View {
        // No `step`: the slider would snap to it and couldn't glide.
        Slider(
            value: Binding(
                get: { draft ?? shown ?? value },
                set: { newValue in
                    let newValue = wholeNumbers ? newValue.rounded() : newValue
                    draft = newValue
                    onChange?(newValue)
                }
            ),
            in: range
        ) { editing in
            if editing {
                animation?.cancel()
                return
            }
            if let draft {
                shown = draft
                onCommit?(draft)
            }
            draft = nil
        }
        .onChange(of: value) { old, new in
            guard draft == nil else { return }
            // Values read as the panel opens are already there when it does,
            // as in Control Center; only later changes glide.
            if !window.isVisible || ContinuousClock.now - window.shownAt < .milliseconds(400) {
                animation?.cancel()
                shown = new
            } else {
                glide(from: shown ?? old, to: new)
            }
        }
        // Starts where the value is; a change while hidden isn't glided to.
        .onAppear { shown = value }
        .background(WindowShowingReader(showing: window))
        .onDisappear { animation?.cancel() }
    }

    /// The slider can't be animated directly, so the knob is moved frame by
    /// frame along a spring.
    private func glide(from start: Double, to target: Double) {
        animation?.cancel()
        let spring = Spring(duration: 0.5, bounce: 0.2)
        animation = Task { @MainActor in
            let began = ContinuousClock.now
            while !Task.isCancelled {
                let elapsed = (ContinuousClock.now - began) / .seconds(1)
                if elapsed >= spring.settlingDuration { break }
                let progress = spring.value(target: 1.0, time: elapsed)
                // The bounce may overshoot; the slider stays in its range.
                shown = min(max(start + (target - start) * progress, range.lowerBound), range.upperBound)
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { shown = target }
        }
    }
}

/// When a window last came on screen. The menu bar panel isn't rebuilt
/// each time it opens, and changes made while it was closed reach its views
/// only once it's open again.
@MainActor
final class WindowShowing {
    fileprivate(set) var shownAt = ContinuousClock.now
    fileprivate weak var window: NSWindow?

    var isVisible: Bool { window?.occlusionState.contains(.visible) ?? false }
}

private struct WindowShowingReader: NSViewRepresentable {
    let showing: WindowShowing

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.showing = showing
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        var showing: WindowShowing?
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            showing?.window = window
            guard let window else { return }
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let showing = self?.showing, showing.isVisible else { return }
                    showing.shownAt = .now
                }
            }
        }
    }
}
