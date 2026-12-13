import AppKit
import Combine

/// Where the buttons of the tools are, which the layer of the attributes points at. The content of
/// the editor window knows; a test has a stand-in.
@MainActor
protocol AttributeLayerAnchoring: AnyObject {
    /// Where the button of `tool` is on the screen, nil while that is not known: before the bar
    /// is laid out, or with no window.
    func frameOnScreen(of tool: EditorTool) -> CGRect?
    /// Sends when the buttons are somewhere else than they were.
    var toolFramesChanged: AnyPublisher<Void, Never> { get }
}

/// What the controller of the layer needs to know of the editor window, asked each time: a test
/// says it by hand, and the window itself is only what the notifications are about.
@MainActor
struct AttributeLayerWindowFacts {
    /// Whether the window is on the screen: visible, and not minimized.
    var isOnScreen: () -> Bool
    /// Whether a sheet is on the window.
    var hasSheet: () -> Bool
    /// The frame of the window, on the screen.
    var frame: () -> CGRect
    /// The usable part of the display the window is on, on the screen.
    var visibleFrame: () -> CGRect?

    /// What `window` says.
    static func live(_ window: NSWindow) -> AttributeLayerWindowFacts {
        AttributeLayerWindowFacts(
            isOnScreen: { [weak window] in
                guard let window else { return false }
                return window.isVisible && !window.isMiniaturized
            },
            hasSheet: { [weak window] in window?.attachedSheet != nil },
            frame: { [weak window] in window?.frame ?? .zero },
            visibleFrame: { [weak window] in window?.screen?.visibleFrame })
    }
}

/// What decides whether the layer of the attributes of an editor window is on the screen, and
/// where (M10.4, ADR-041): the state says whether there is something to show, the geometry says
/// where it goes, the window says whether it is there to be shown over, and the layer
/// (`AttributeLayerPresenting`) is told.
///
/// The decision is made again whenever any of that changes, and the layer is told only when
/// the decision is another than it was. The work is done in a turn of the main loop of its own
/// after a change of the state, which gives the card time to take the size of what it shows now;
/// a move or a resize of the window is answered at once, so that the layer is not a turn behind
/// the window it is meant to be on.
///
/// The layer is off the screen while the window is minimized, going full screen or coming back
/// from it, has a sheet (a sheet is the window's, and the layer would be a control of it that is
/// out of the sheet's reach), or is not visible, and when the state has no layer to show or the
/// user put it away.
@MainActor
final class AttributeLayerController {
    private let window: NSWindow
    private let state: EditorState
    private let anchors: any AttributeLayerAnchoring
    private let presenter: any AttributeLayerPresenting
    private let scheduler: any Scheduler
    private let facts: AttributeLayerWindowFacts

    private var subscriptions: Set<AnyCancellable> = []
    private var pending: ScheduledWork?
    private var isChangingFullScreen = false
    /// Puts an end to a transition that the system does not: one that fails sends no word that
    /// it is over, and the layer must not stay away for good.
    private var fullScreenGuard: ScheduledWork?
    private var isClosed = false

    /// How long a full-screen transition is waited for before the layer comes back whether it
    /// is over or not (the system's own takes about a second).
    static let fullScreenTimeout: TimeInterval = 3

    /// Where the layer was last put, nil while it is off the screen.
    private(set) var placement: AttributeLayerGeometry.Placement?

    /// - Parameters:
    ///   - window: The editor window, which the layer is above, and goes with: the notifications
    ///     that are about it are the ones that matter.
    ///   - anchors: Where the buttons of the tools are.
    ///   - presenter: The layer.
    ///   - scheduler: What gives the turn of the main loop after a change.
    ///   - facts: What the window is like now; by default what `window` says.
    init(
        window: NSWindow, state: EditorState, anchors: any AttributeLayerAnchoring,
        presenter: any AttributeLayerPresenting, scheduler: any Scheduler = MainScheduler(),
        facts: AttributeLayerWindowFacts? = nil
    ) {
        self.window = window
        self.state = state
        self.anchors = anchors
        self.presenter = presenter
        self.scheduler = scheduler
        self.facts = facts ?? .live(window)
        observe()
    }

    // MARK: Deciding

    /// Decides now, and tells the layer if that is another than what it was told.
    func refresh() {
        pending?.cancel()
        pending = nil
        guard !isClosed else { return }
        guard let target = target() else {
            guard placement != nil else { return }
            placement = nil
            presenter.hide()
            return
        }
        guard target != placement else { return }
        placement = target
        presenter.show(target)
    }

    /// Where the layer goes now, nil when it is not on the screen.
    private func target() -> AttributeLayerGeometry.Placement? {
        guard state.isAttributeLayerShown, facts.isOnScreen(), !isChangingFullScreen,
            !facts.hasSheet(), let anchor = anchors.frameOnScreen(of: state.tool),
            let visible = facts.visibleFrame()
        else { return nil }
        let size = presenter.fittingSize()
        guard size.width > 0, size.height > 0 else { return nil }
        return AttributeLayerGeometry.place(
            anchor: anchor, window: facts.frame(), visible: visible, size: size)
    }

    /// Decides in a turn of its own, once for all the changes of that turn.
    func refreshSoon() {
        guard !isClosed, pending == nil else { return }
        pending = scheduler.schedule(after: 0) { [weak self] in
            self?.pending = nil
            self?.refresh()
        }
    }

    /// The window is closing: the layer goes, and does not come back.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        pending?.cancel()
        pending = nil
        fullScreenGuard?.cancel()
        fullScreenGuard = nil
        subscriptions.removeAll()
        placement = nil
        presenter.hide()
    }

    // MARK: Watching

    private func observe() {
        state.objectWillChange.sink { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSoon() }
        }
        .store(in: &subscriptions)
        anchors.toolFramesChanged.sink { [weak self] in
            MainActor.assumeIsolated { self?.refreshSoon() }
        }
        .store(in: &subscriptions)

        let center = NotificationCenter.default
        // The layer is not carried along with the size of the window, and is put where it goes
        // after a move as well: the window may be at the top of the screen now, or not.
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            center.publisher(for: name, object: window).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            .store(in: &subscriptions)
        }
        for name in [
            NSWindow.didChangeScreenNotification, NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification, NSWindow.willBeginSheetNotification,
            NSWindow.didEndSheetNotification,
        ] {
            center.publisher(for: name, object: window).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshSoon() }
            }
            .store(in: &subscriptions)
        }
        center.publisher(for: NSApplication.didChangeScreenParametersNotification).sink {
            [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSoon() }
        }
        .store(in: &subscriptions)

        // The window goes full screen and comes back in a move of its own, which the layer does
        // not follow: it is off the screen for the whole of it, and put where it goes after.
        for (name, changing) in [
            (NSWindow.willEnterFullScreenNotification, true),
            (NSWindow.willExitFullScreenNotification, true),
            (NSWindow.didEnterFullScreenNotification, false),
            (NSWindow.didExitFullScreenNotification, false),
        ] {
            center.publisher(for: name, object: window).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.fullScreenTransition(changing: changing) }
            }
            .store(in: &subscriptions)
        }
    }

    /// The window starts going full screen or coming back (`changing`), or has done it.
    private func fullScreenTransition(changing: Bool) {
        fullScreenGuard?.cancel()
        fullScreenGuard = nil
        isChangingFullScreen = changing
        guard changing else {
            refreshSoon()
            return
        }
        refresh()
        fullScreenGuard = scheduler.schedule(after: Self.fullScreenTimeout) { [weak self] in
            self?.fullScreenGuard = nil
            self?.isChangingFullScreen = false
            self?.refresh()
        }
    }
}
