import AppKit
import os

/// What the mouse does on the overlay, as the overlay reports it. Points are in AppKit's global
/// coordinates.
enum SelectionInput: Equatable, Sendable {
    case mouseMoved(CGPoint)
    case mouseDown(CGPoint)
    case mouseDragged(CGPoint)
    case mouseUp(CGPoint)
    /// The right button, or Control with a click, went down: the user gives up.
    case rightMouseDown
}

/// The overlays on screen, one for each display. The session drives them and they report the
/// mouse. The real ones are windows; tests use stand-ins.
@MainActor
protocol SelectionSurface: AnyObject {
    /// Puts the overlays on screen. From now on every move and click is reported to `onInput`.
    func present(onInput: @escaping @MainActor (SelectionInput) -> Void)
    /// Shows `scenes`, by display ID.
    func update(_ scenes: [CGDirectDisplayID: SelectionScene])
    /// Takes all the overlays off the screen at once.
    func dismiss()
}

/// The Esc key for as long as a session lasts. It is a global hot key, so it reaches the app no
/// matter who is in front, and so that other apps do not get the key while the overlay is up
/// (ADR-017).
struct EscapeKey {
    /// Starts listening and calls `handler` for each press. Returns false when the system did not
    /// accept the key.
    var start: @MainActor (_ handler: @escaping @MainActor () -> Void) -> Bool
    /// Stops listening. Does nothing when nothing is listening.
    var stop: @MainActor () -> Void
}

/// The app in front, as far as a session has to care. Apps are told apart by process ID.
struct SelectionFocus {
    var ownPID: pid_t
    /// The app in front now, if there is one.
    var frontmostPID: @MainActor () -> pid_t?
    /// Asks the system to make this app the one in front. A region session does it to get the
    /// crosshair, which the system only lets the front app show.
    var activateSelf: @MainActor () -> Void
    /// Gives the front to another app. Does nothing when that app has quit.
    var activate: @MainActor (pid_t) -> Void
}

/// One selection session, from the overlays going up to the user choosing or giving up
/// (F-001, F-002).
///
/// It joins the parts: `SelectionModel` says what the mouse selects, the surface draws it, the
/// Esc key and the triggers end it from outside, and the focus is given back at the end of a
/// region session. It ends exactly once, whatever comes first.
@MainActor
final class SelectionSession {
    private var model: SelectionModel
    private let mode: SelectionModel.Mode
    private let surface: any SelectionSurface
    private let escape: EscapeKey
    private let focus: SelectionFocus
    private let triggers: SelectionTriggers
    private let mouseLocation: @MainActor () -> CGPoint

    private var onFinish: (@MainActor (SelectionOutcome) -> Void)?
    /// What the surface shows now, so that an input that changes nothing draws nothing.
    private var drawn: [CGDirectDisplayID: SelectionScene] = [:]
    /// The app that was in front when a region session began and gets the front back. Nil when
    /// nothing was in front, or when it was this app itself.
    private var previousApp: pid_t?
    private var isStarted = false
    private var isFinished = false

    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

    /// - Parameter mouseLocation: Where the mouse is now. A window session highlights the window
    ///   under it from the first picture on, without waiting for the mouse to move.
    init(
        mode: SelectionModel.Mode, displays: [FrozenDisplay], candidates: [WindowCandidate],
        surface: any SelectionSurface, escape: EscapeKey, focus: SelectionFocus,
        triggers: SelectionTriggers,
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.mode = mode
        model = SelectionModel(mode: mode, displays: displays, candidates: candidates)
        self.surface = surface
        self.escape = escape
        self.focus = focus
        self.triggers = triggers
        self.mouseLocation = mouseLocation
    }

    /// Shows the overlays and starts listening. `onFinish` is called once, with how the session
    /// ended, after everything is put back: the overlays are gone, the keys are let go and the
    /// front is given back. Starting a session that has started does nothing.
    func start(onFinish: @escaping @MainActor (SelectionOutcome) -> Void) {
        guard !isStarted else { return }
        isStarted = true
        self.onFinish = onFinish

        if mode == .region {
            previousApp = focus.frontmostPID().flatMap { $0 == focus.ownPID ? nil : $0 }
        }
        if mode == .window { model.mouseMoved(to: mouseLocation()) }
        surface.present { [weak self] input in self?.handle(input) }
        redraw()
        if mode == .region { focus.activateSelf() }
        if !escape.start({ [weak self] in self?.cancel() }) {
            // Right click still cancels. Only the key is missing.
            log.error("the Esc hot key could not be registered: the session goes on without it")
        }
        triggers.start { [weak self] in self?.cancel() }
    }

    /// Runs the session and returns how it ended.
    func run() async -> SelectionOutcome {
        guard !isStarted else { return .cancelled }
        return await withCheckedContinuation { continuation in
            start { continuation.resume(returning: $0) }
        }
    }

    /// Ends the session without a selection. Does nothing once it has ended.
    func cancel() {
        finish(.cancelled)
    }

    // MARK: - Input

    private func handle(_ input: SelectionInput) {
        guard !isFinished else { return }
        switch input {
        case .rightMouseDown:
            finish(.cancelled)
        case .mouseMoved(let point):
            model.mouseMoved(to: point)
            redraw()
        case .mouseDown(let point):
            model.mouseDown(at: point)
            redraw()
        case .mouseDragged(let point):
            model.mouseDragged(to: point)
            redraw()
        case .mouseUp(let point):
            if let outcome = model.mouseUp(at: point) {
                finish(outcome)
            } else {
                redraw()
            }
        }
    }

    private func redraw() {
        guard model.scenes != drawn else { return }
        drawn = model.scenes
        surface.update(drawn)
    }

    // MARK: - Ending

    private func finish(_ outcome: SelectionOutcome) {
        guard isStarted, !isFinished else { return }
        isFinished = true
        triggers.stop()
        escape.stop()
        surface.dismiss()
        if mode == .region { giveTheFrontBack() }
        let deliver = onFinish
        onFinish = nil
        deliver?(outcome)
    }

    /// A region session made this app the one in front. Whoever was in front before gets it
    /// back, unless the user has moved on since: then this app is no longer in front, and the
    /// front is not taken from the app the user chose.
    private func giveTheFrontBack() {
        guard let previousApp, focus.frontmostPID() == focus.ownPID else { return }
        focus.activate(previousApp)
    }
}
