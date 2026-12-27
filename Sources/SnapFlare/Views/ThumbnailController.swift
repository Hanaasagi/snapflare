import AppKit

/// Shows the thumbnail of a new screenshot in the bottom-right corner of its display and runs its
/// life from there: slide in, countdown, slide out (F-004).
///
/// `ThumbnailLifecycle` decides what has to happen. This class only carries it out with a window,
/// a timer and an animation. Nothing of that is covered by unit tests, because it needs a real
/// screen; the L4 steps of F-004 check it.
@MainActor
final class ThumbnailController {
    /// A screenshot to show, and everything the thumbnail needs to drag it out.
    struct Request {
        let shot: Shot
        /// The encoding the clipboard and the file use as well. A drag reuses it.
        let png: EncodedPNG
        /// When the screenshot was taken. The dragged file is named after that moment.
        let capturedAt: Date
        /// The display the screenshot was taken from. The thumbnail appears there.
        let displayID: CGDirectDisplayID
        /// Called, on any thread, when a drag could not deliver the file.
        let onDragFailure: @Sendable (Error) -> Void
        /// Called when the thumbnail is clicked, which opens the screenshot in the editor. The
        /// thumbnail slides out as it does when it is closed.
        let onEdit: @MainActor () -> Void
    }

    /// How the thumbnail stays on screen while the user slides between desktops, and the only
    /// place that chooses it (ADR-014). A build for the Mac App Store needs `PublicWindowPinning`
    /// here, and also a build without `SkyLightBackend`, which still names the private calls.
    static let defaultPinning: any ThumbnailPinning = OverlaySpacePinning()

    static let shared = ThumbnailController(pinning: defaultPinning)

    /// Releases what the pinning holds. Called when the app quits.
    static func tearDown() {
        defaultPinning.tearDown()
    }

    /// How far the thumbnail travels to the right while it fades in and out. A slide from beyond
    /// the edge of the display would show the thumbnail on a display next to it.
    private static let slideDistance: CGFloat = 48
    private static let slideDuration: TimeInterval = 0.3

    private struct Presentation {
        let panel: NSPanel
        /// Where the thumbnail rests.
        let frame: CGRect
        let generation: Int
        let request: Request
    }

    private var lifecycle = ThumbnailLifecycle()
    /// The screenshot waiting to be shown. A newer one takes its place.
    private var staged: Request?
    private var presentation: Presentation?
    /// Changes whenever a thumbnail is put on screen or taken off it, so that a callback of a
    /// thumbnail that is gone can tell and does nothing.
    private var generation = 0
    private var timer: Task<Void, Never>?
    /// Changes whenever the countdown is started or cancelled, for the same reason.
    private var timerToken = 0
    /// What the latest drag carries. The destination may ask for the file after the drag session
    /// and the thumbnail are gone, so something has to keep the promise alive until then. Whether
    /// AppKit does that itself is not known (ADR-012); this does it in any case.
    private var retainedPromise: ScreenshotFilePromise?

    private let pinning: any ThumbnailPinning
    /// Gives the screenshot to a pin when the pin button is clicked (F-105).
    private let handOffToPin: @MainActor (PinController.Request) -> Void

    private init(
        pinning: any ThumbnailPinning,
        handOffToPin: @escaping @MainActor (PinController.Request) -> Void = {
            PinController.shared.pin($0)
        }
    ) {
        self.pinning = pinning
        self.handOffToPin = handOffToPin
        // The controller lives as long as the app, so this observer is never removed.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The queue is the main queue.
            MainActor.assumeIsolated { self?.handle(.displaysChanged) }
        }
    }

    /// Shows the thumbnail of `request`, replacing the one on screen. During a drag it waits for
    /// the drag to end.
    func show(_ request: Request) {
        staged = request
        handle(.shotStaged)
    }

    /// Takes the thumbnail off the screen at once, without the slide-out, for something that needs
    /// the screen to itself. A drag in progress ends first. Does nothing when no thumbnail is on
    /// screen.
    func dismiss() {
        handle(.dismissRequested)
    }

    // MARK: - Lifecycle

    private func handle(_ event: ThumbnailLifecycle.Event) {
        for effect in lifecycle.handle(event) {
            perform(effect)
        }
    }

    /// Handles an event of the thumbnail with `generation`, unless that thumbnail is gone.
    private func handle(_ event: ThumbnailLifecycle.Event, from generation: Int) {
        guard generation == self.generation else { return }
        handle(event)
    }

    private func perform(_ effect: ThumbnailLifecycle.Effect) {
        switch effect {
        case .startTimer: startTimer()
        case .cancelTimer: cancelTimer()
        case .handOffToPin: handOff()
        case .slideOut: slideOut()
        case .closeNow: closePresentation()
        case .showStaged: showStaged()
        }
    }

    // MARK: - Countdown

    private func startTimer() {
        cancelTimer()
        let token = timerToken
        timer = Task { [weak self] in
            try? await Task.sleep(for: ThumbnailLifecycle.dwell)
            guard !Task.isCancelled else { return }
            self?.timerFired(token: token)
        }
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
        timerToken += 1
    }

    private func timerFired(token: Int) {
        guard token == timerToken else { return }
        handle(.timerFired)
    }

    // MARK: - Window

    private func showStaged() {
        guard let request = staged else { return }
        staged = nil
        // The display may be gone since the capture; then there is nowhere to show it.
        guard let screen = NSScreen.screens.first(where: { $0.displayID == request.displayID })
        else { return }

        generation += 1
        let generation = generation
        let size = ThumbnailGeometry.boxSize(for: request.shot.pointSize)
        let frame = ThumbnailGeometry.frame(size: size, in: screen.visibleFrame)

        let view = ThumbnailContentView(shot: request.shot) { [self] in
            makePromise(for: request)
        }
        view.locale = LanguageStore.shared.snapshot.uiLocale
        view.onHoverChanged = { [weak self] hovering in
            self?.handle(hovering ? .cursorEntered : .cursorExited, from: generation)
        }
        view.onClose = { [weak self] in self?.handle(.closeClicked, from: generation) }
        view.onPin = { [weak self] in self?.handle(.pinClicked, from: generation) }
        view.onClick = { [weak self] in
            // The thumbnail has done its job: it goes the way it goes when it is closed.
            self?.handle(.closeClicked, from: generation)
            request.onEdit()
        }
        view.onDragBegan = { [weak self] in self?.handle(.dragBegan, from: generation) }
        view.onDragEnded = { [weak self] accepted, cursorInside in
            self?.handle(
                .dragEnded(accepted: accepted, cursorInside: cursorInside), from: generation)
        }

        let panel = ThumbnailPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.contentView = view
        // The presentation keeps the panel alive; closing must not release it again.
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        // Above full-screen apps and on every Space, like the flash.
        panel.level = pinning.level
        panel.collectionBehavior = pinning.collectionBehavior
        presentation = Presentation(
            panel: panel, frame: frame, generation: generation, request: request)

        let cursorInside = frame.contains(NSEvent.mouseLocation)
        view.setHovering(cursorInside)

        panel.setFrame(frame.offsetBy(dx: Self.slideDistance, dy: 0), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        // Moved once it is on screen. It is still transparent, so nothing shows of the move.
        pinning.pin(windowNumber: panel.windowNumber)
        animate(panel, to: frame, alpha: 1, timing: .easeOut)

        handle(.appeared(cursorInside: cursorInside))
    }

    /// Gives the screenshot to a pin, which grows from where the thumbnail rests. The thumbnail
    /// itself is closed by the effect that follows.
    private func handOff() {
        guard let presentation else { return }
        let request = presentation.request
        handOffToPin(
            PinController.Request(
                shot: request.shot, png: request.png, capturedAt: request.capturedAt,
                arrival: .handOff(from: presentation.frame), displayID: request.displayID,
                onDragFailure: request.onDragFailure))
    }

    private func slideOut() {
        guard let presentation else {
            handle(.slideOutFinished)
            return
        }
        let generation = presentation.generation
        // A thumbnail on its way out cannot be grabbed: the window must not close while a drag
        // that started on it is still running.
        presentation.panel.ignoresMouseEvents = true
        animate(
            presentation.panel, to: presentation.frame.offsetBy(dx: Self.slideDistance, dy: 0),
            alpha: 0, timing: .easeIn
        ) { [weak self] in
            self?.handle(.slideOutFinished, from: generation)
        }
    }

    private func closePresentation() {
        cancelTimer()
        generation += 1
        presentation?.panel.close()
        presentation = nil
    }

    private func animate(
        _ panel: NSPanel, to frame: CGRect, alpha: CGFloat, timing: CAMediaTimingFunctionName,
        completion: (@MainActor () -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.slideDuration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        } completionHandler: {
            // AppKit calls this on the main thread.
            MainActor.assumeIsolated { completion?() }
        }
    }

    // MARK: - Drag

    private func makePromise(for request: Request) -> NSFilePromiseProvider {
        let promise = ScreenshotFilePromise(
            png: request.png, capturedAt: request.capturedAt,
            template: String(localized: "file.screenshot.name", bundle: .snapflare),
            folder: .live, onFailure: request.onDragFailure)
        retainedPromise = promise
        return promise
    }
}

/// A panel that never takes the keyboard focus or the active state from the app in front.
private final class ThumbnailPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
