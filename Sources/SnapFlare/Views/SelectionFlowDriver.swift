import AppKit
import QuartzCore

/// Drives the selection flow for one surface (F-024): owns the playback state machine, the frame
/// ticker and the layer. The host translates its own state into the normalized inputs of
/// `update(rect:visible:scale:handoffPhase:)` and adds `layer` to its layer tree; the driver owns the
/// edge-triggering (appear) so that logic lives in one place. The flow plays while the selection
/// is visible — idle, dragged or annotated. The ticker runs only
/// while the flow is active and stops when it hides, so repeated captures never accumulate
/// animations.
@MainActor
final class SelectionFlowDriver {
    /// The layer the host puts in its tree, above the static border and below the marks.
    let layer = SelectionFlowLayer()
    private let playback: SelectionFlowPlayback
    private let ticker: FrameTicker

    private var rect: CGRect = .zero
    private var running = false
    private var started = false

    /// - Parameters:
    ///   - ticker: the frame source; a test moves it by hand.
    ///   - now: the monotonic clock; a test moves it by hand.
    init(
        ticker: FrameTicker = DisplayLinkTicker(preferred: 60),
        now: @escaping () -> TimeInterval = { CACurrentMediaTime() }
    ) {
        playback = SelectionFlowPlayback(now: now)
        self.ticker = ticker
    }

    /// The head's share of the perimeter to hand to the next surface, or nil when nothing is
    /// presenting (so a fresh surface fades in rather than continuing a phase that never ran).
    var phase: CGFloat? { started ? playback.phase : nil }

    var reduceMotion: Bool {
        get { playback.reduceMotion }
        set {
            playback.reduceMotion = newValue
            if newValue {
                started = false
                stop()
            }
        }
    }

    /// Reconcile the flow with the host's current state. `rect` is the selection in the host's own
    /// coordinates (y-up or y-down alike; the layer normalizes its drawing). `visible` is whether
    /// the selection is there to carry a flow; the flow plays while it is visible (idle, dragged or
    /// annotated). `scale` is screen points per path point (the editor's zoom). `handoffPhase` seeds
    /// the first appearance from a previous surface, skipping the fade.
    func update(
        rect: CGRect,
        visible: Bool,
        scale: CGFloat = 1,
        handoffPhase: CGFloat? = nil
    ) {
        self.rect = rect
        playback.parameters.scale = scale
        layer.flow.parameters.scale = scale
        guard visible, perimeter > 0 else {
            started = false
            disappear()
            return
        }
        if !started {
            started = true
            playback.appear(
                rect: rect, phase: handoffPhase, animated: handoffPhase == nil)
            start()
        }
        // Position follows the selection synchronously, in the same turn as the static border;
        // the ticker only advances the comet phase and the fade.
        playback.resize(to: rect)
        layer.update(rect: rect, output: playback.output)
    }

    /// Cancelled, captured, or closed: stop and clear. Resetting `started` lets a later
    /// `update(visible: true)` present again, and makes `phase` nil while nothing is presenting.
    func disappear() {
        started = false
        playback.disappear()
        stop()
    }

    /// Match the layer's raster scale to the window's backing scale so the flow is crisp on
    /// Retina; sublayers do not inherit it. The host calls this on attach and on backing change.
    func setBackingScale(_ scale: CGFloat) {
        layer.contentsScale = scale
        layer.setNeedsDisplay()
    }

    private var perimeter: CGFloat { SelectionFlow.perimeter(of: rect) ?? 0 }

    private func start() {
        guard !running, !reduceMotion else { return }
        running = true
        ticker.start { [weak self] in self?.frame() }
    }

    private func stop() {
        running = false
        ticker.stop()
        layer.flowOpacity = 0
        layer.setNeedsDisplay()
    }

    private func frame() {
        let out = playback.tick(rect: rect)
        layer.update(rect: rect, output: out)
        if !out.isActive { stop() }
    }
}
