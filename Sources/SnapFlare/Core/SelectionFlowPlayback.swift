import CoreGraphics
import Foundation

/// When the selection flow plays and pauses (F-024). A state machine over an injected monotonic
/// clock: the adapter ticks it once a frame to advance the head, and reads `output` to place the
/// layer between frames. No AppKit and no real clock, so a test moves time by hand.
///
/// The flow plays whenever a selection is visible — idle, being dragged, or annotated. The head
/// advances by elapsed time each tick. A resize remaps the head to keep its edge and its fraction
/// along that edge (`SelectionFlow.remap`), so the flow stretches with the border instead of
/// sliding along it; the head's share of the perimeter (`phase`) is kept for handing off between
/// surfaces. Paused time never counts toward movement.
@MainActor
final class SelectionFlowPlayback {
    enum State: Equatable {
        /// No selection, finished, or reduced motion.
        case hidden
        /// Opacity ramping up; the heads already move.
        case fadingIn
        /// Full opacity, heads advancing.
        case playing
    }

    struct Output: Equatable {
        var opacity: CGFloat
        var head: CGFloat
        /// Whether the adapter should keep its ticker running.
        var isActive: Bool
    }

    private(set) var state: State = .hidden
    var parameters: SelectionFlow.Parameters
    /// Reduced motion: only the static border, no flow.
    var reduceMotion = false

    private let now: () -> TimeInterval
    private var head: CGFloat = 0
    private var lastRect: CGRect = .zero
    private var lastTick: TimeInterval = 0
    private var fadeStart: TimeInterval = 0

    init(
        parameters: SelectionFlow.Parameters = .default,
        now: @escaping () -> TimeInterval
    ) {
        self.parameters = parameters
        self.now = now
    }

    private var perimeter: CGFloat { SelectionFlow.perimeter(of: lastRect) ?? 0 }

    /// The head as a share of the perimeter, for handing off between surfaces.
    var phase: CGFloat {
        perimeter > 0 ? head / perimeter : 0
    }

    /// A selection becomes visible. `phase` seeds the head (a handoff keeps it); `animated` false
    /// starts at full opacity at once (the #1 → #2 handoff), true fades in.
    func appear(rect: CGRect, phase: CGFloat? = nil, animated: Bool = true) {
        let p = SelectionFlow.perimeter(of: rect) ?? 0
        guard p > 0, !reduceMotion else { return }
        head = (phase ?? self.phase) * p
        lastRect = rect
        lastTick = now()
        if animated {
            state = .fadingIn
            fadeStart = lastTick
        } else {
            state = .playing
        }
    }

    /// Cancelled, captured, or the overlay closed: stop.
    func disappear() {
        state = .hidden
    }

    /// Keep the head on its edge at the same fraction when the selection changes size, so a
    /// continuous drag stretches the flow with the border. No time advances here.
    func resize(to rect: CGRect) {
        guard SelectionFlow.perimeter(of: rect) != nil else { return }
        if SelectionFlow.perimeter(of: lastRect) != nil, rect != lastRect {
            head = SelectionFlow.remap(head, from: lastRect, to: rect)
        }
        lastRect = rect
    }

    /// Advance one animation frame: move the head by the elapsed time while fading or playing,
    /// run the fade transition, and report what to draw.
    func tick(rect: CGRect) -> Output {
        let t = now()
        let dt = max(0, t - lastTick)
        lastTick = t
        let p = SelectionFlow.perimeter(of: rect) ?? 0
        guard p > 0, !reduceMotion else {
            return Output(opacity: 0, head: head, isActive: false)
        }
        resize(to: rect)
        let step = parameters.speed / parameters.scale * dt
        switch state {
        case .hidden:
            break
        case .fadingIn:
            head = SelectionFlow.mod(head + step, p)
            if opacity(at: t) >= 1 { state = .playing }
        case .playing:
            head = SelectionFlow.mod(head + step, p)
        }
        return Output(opacity: opacity(at: t), head: head, isActive: state != .hidden)
    }

    /// What to draw right now, without advancing: the adapter places the layer with this the
    /// moment the selection moves, between animation frames.
    var output: Output {
        guard !reduceMotion else { return Output(opacity: 0, head: head, isActive: false) }
        return Output(opacity: opacity(at: now()), head: head, isActive: state != .hidden)
    }

    private func opacity(at t: TimeInterval) -> CGFloat {
        switch state {
        case .hidden:
            return 0
        case .fadingIn:
            return parameters.fadeIn > 0 ? min(max((t - fadeStart) / parameters.fadeIn, 0), 1) : 1
        case .playing:
            return 1
        }
    }
}
