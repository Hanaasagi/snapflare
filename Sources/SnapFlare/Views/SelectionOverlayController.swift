import AppKit
import SwiftUI
import os

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "selection")

/// The overlays of a selection session on the real screen: one borderless panel for each display,
/// holding the frozen picture and the layer that takes the mouse (F-001, F-002, ADR-017).
///
/// The panels are not activating, so showing them does not take the front from the app the user
/// is in; whether the app becomes the front one is for the session to decide. They sit above the
/// menu bar, on every desktop space and over full-screen apps, and they hold no shadow and no
/// background, so what the user sees is only the picture.
///
/// Panels need a real screen, so this class has no unit test: what it does is put the pieces
/// together, and the pieces are tested. The windows themselves are for the L4 steps of F-001 and
/// F-002, after a probe on a real controller.
@MainActor
final class SelectionOverlayController: SelectionSurface {
    /// A panel that can be the key window, which the borderless style cannot be by itself, and
    /// never the main one.
    private final class OverlayPanel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }
    }

    private struct Piece {
        let id: CGDirectDisplayID
        let frame: CGRect
        let panel: OverlayPanel
        let picture: SelectionPictureView
        /// What the overlay says about a scrolling capture until the user begins to choose; nil
        /// when the session has no words for it. Whether it is shown is `isHintShown`.
        let hint: NSView?
        let events: SelectionEventView
    }

    /// How often window mode asks for the mouse position, per second. Window mode is not sure to
    /// be sent mouse moves by a panel that never became the front app's, so the position is also
    /// read here; the picture does not change unless the mouse is over another window, so a
    /// repeated position costs nothing.
    private static let pollRate = 30.0

    private let mode: SelectionModel.Mode
    private let displays: [FrozenDisplay]
    private let hint: SelectionText.Hint?
    private let locale: Locale
    private let mouseLocation: @MainActor () -> CGPoint

    private var pieces: [Piece] = []
    private var poller: Timer?
    private var lastPolled: CGPoint?
    /// What the choice is for now.
    private var purpose: SelectionPurpose
    /// Whether a selection is on any display.
    private var isChoosing = false

    /// - Parameters:
    ///   - displays: The displays to cover, each with its frozen picture.
    ///   - hint: What to say over every display, while the choice is for a scrolling capture and
    ///     the user has not begun to choose: a plain region cannot tell by looking at it (F-101).
    ///     Nil for a session that has no words for it.
    ///   - purpose: What the choice is for at the start. The session changes it with
    ///     `show(purpose:)`.
    ///   - mouseLocation: Where the mouse is now, in global coordinates.
    init(
        mode: SelectionModel.Mode, displays: [FrozenDisplay], hint: SelectionText.Hint? = nil,
        purpose: SelectionPurpose = .screenshot, locale: Locale = .current,
        mouseLocation: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation }
    ) {
        self.mode = mode
        self.displays = displays
        self.hint = hint
        self.purpose = purpose
        self.locale = locale
        self.mouseLocation = mouseLocation
    }

    // MARK: - SelectionSurface

    func present(onInput: @escaping @MainActor (SelectionInput) -> Void) {
        guard pieces.isEmpty else { return }
        #if DEBUG
            let clock = ContinuousClock()
            let start = clock.now
        #endif
        pieces = displays.map { makePiece(for: $0, onInput: onInput) }
        for piece in pieces {
            piece.panel.orderFrontRegardless()
            // Before the session asks for the front, which comes after this: the crosshair set
            // while the app is behind is lost, so it is set again once the app is in front.
            piece.events.watchActivation()
        }
        // The panel on the display under the mouse takes the keyboard.
        let mouse = mouseLocation()
        if let key = pieces.first(where: { $0.frame.contains(mouse) }) ?? pieces.first {
            key.panel.makeKey()
            key.panel.makeFirstResponder(key.events)
        }
        if mode == .window { startPolling(onInput: onInput) }
        // Dev builds only (ADR-011): with the time the pictures took, this is the 200 ms budget.
        #if DEBUG
            let panels = pieces.count
            log.info(
                """
                overlay shown: \(panels) panel(s) in \
                \((clock.now - start).milliseconds, format: .fixed(precision: 1)) ms
                """)
        #endif
    }

    func update(_ scenes: [CGDirectDisplayID: SelectionScene]) {
        // The hint is for the moment before the user begins: a selection on any display ends it
        // on all of them.
        isChoosing = scenes.values.contains { $0.highlight != nil }
        for piece in pieces {
            piece.picture.scene = scenes[piece.id] ?? SelectionScene()
        }
        applyHint()
    }

    func show(purpose: SelectionPurpose) {
        self.purpose = purpose
        applyHint()
    }

    /// Shows the hint on every display, or hides it, as the purpose and the selection say.
    private func applyHint() {
        let shown = purpose.showsHint(isChoosing: isChoosing)
        for piece in pieces {
            piece.hint?.isHidden = !shown
        }
    }

    func dismiss() {
        poller?.invalidate()
        poller = nil
        lastPolled = nil
        for piece in pieces {
            piece.events.stopWatchingActivation()
            piece.panel.orderOut(nil)
        }
        for piece in pieces {
            piece.panel.close()
        }
        pieces = []
    }

    // MARK: - Building

    private func makePiece(
        for display: FrozenDisplay, onInput: @escaping @MainActor (SelectionInput) -> Void
    ) -> Piece {
        let size = display.frame.size
        let panel = OverlayPanel(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        // After isFloatingPanel, which sets the level itself.
        panel.level = .screenSaver
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        // Without this the window server pops a full-screen panel in (a scale from 98 % with an
        // overshoot, about 270 ms) and fades it out while it shrinks (about 250 ms). On a
        // full-screen picture of the screen that is a visible jolt at both ends of a session.
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]

        let picture = SelectionPictureView(
            picture: display.shot.image, size: size, scale: display.scale, locale: locale)
        let events = SelectionEventView(
            size: size, displayOrigin: display.frame.origin, showsCrosshair: mode == .region)
        // Dev builds only (ADR-011): which clicks reach the overlay is the first thing to look at
        // when a session cannot be dragged. Moves and drags are too many to log.
        #if DEBUG
            events.onInput = { input in
                switch input {
                case .mouseDown, .mouseUp, .rightMouseDown:
                    log.info("overlay input: \(String(describing: input), privacy: .public)")
                case .mouseMoved, .mouseDragged:
                    break
                }
                onInput(input)
            }
        #else
            events.onInput = onInput
        #endif
        let hintView = hint.map { makeHintView($0, in: size) }
        hintView?.isHidden = !purpose.showsHint(isChoosing: false)
        let container = NSView(frame: CGRect(origin: .zero, size: size))
        container.addSubview(picture)
        // Under the view that takes the mouse, which covers the whole display.
        if let hintView { container.addSubview(hintView) }
        container.addSubview(events)
        panel.contentView = container
        panel.setFrame(display.frame, display: false)
        return Piece(
            id: display.id, frame: display.frame, panel: panel, picture: picture, hint: hintView,
            events: events)
    }

    private func makeHintView(_ hint: SelectionText.Hint, in size: CGSize) -> NSView {
        let view = NSHostingView(rootView: SelectionHintView(hint: hint))
        view.frame = SelectionGeometry.hintFrame(
            size: view.fittingSize, in: CGRect(origin: .zero, size: size))
        return view
    }

    // MARK: - Polling

    private func startPolling(onInput: @escaping @MainActor (SelectionInput) -> Void) {
        poller?.invalidate()
        lastPolled = mouseLocation()
        let timer = Timer(timeInterval: 1 / Self.pollRate, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll(onInput: onInput) }
        }
        // In the common modes, so that it goes on while a button is held.
        RunLoop.main.add(timer, forMode: .common)
        poller = timer
    }

    private func poll(onInput: @MainActor (SelectionInput) -> Void) {
        let point = mouseLocation()
        guard point != lastPolled else { return }
        lastPolled = point
        onInput(.mouseMoved(point))
    }
}

#if DEBUG
    extension Duration {
        fileprivate var milliseconds: Double {
            Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        }
    }
#endif
