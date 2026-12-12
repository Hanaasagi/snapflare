import Foundation

/// What `EdgeReveal` pulls out and puts away: the panel of the decoration, as the editor window
/// sees it.
@MainActor
protocol EdgeRevealTarget: AnyObject {
    /// Whether the panel is out.
    var isPanelShown: Bool { get }
    /// Whether it may come out at this moment: not while Copy or Save is going on, nor while the
    /// mouse is dragging something.
    var canShowPanel: Bool { get }
    /// Whether the user is in the middle of something in the panel, a number that is being typed,
    /// which a panel that went away would take the keyboard from.
    var isPanelHeld: Bool { get }
    /// Brings the panel out, or puts it away.
    func setPanel(shown: Bool)
}

/// When the panel of the decoration comes out of the right edge of the window and when it goes
/// back (F-005, M10.3). It is the whole of the interaction that is not drawing: where the pointer
/// is, and how long it has been there, becomes "out" or "away".
///
/// The pointer on the tab brings the panel out after `showDelay`, so that a pointer that only
/// crosses the edge on its way somewhere else does not. The panel stays while the pointer is on
/// it or on the tab, and goes back `hideDelay` after the pointer has left both, so that a pointer
/// that strays out of the panel for a moment finds it still there. A click on the tab keeps the
/// panel out: it stays where the pointer is not, until another click lets it go.
///
/// The time comes from a `Scheduler`, so a test moves a clock by hand; what the pointer does and
/// what the panel is come in as calls and go out as calls on the `target`.
@MainActor
final class EdgeReveal {
    /// Where the pointer is, as far as this goes.
    enum Zone: Equatable, Sendable {
        /// Not on the tab, and not on the panel.
        case away
        case tab
        case panel
    }

    /// How long the pointer has to be on the tab before the panel comes out.
    static let showDelay: TimeInterval = 0.15
    /// How long the pointer has to be away before the panel goes back.
    static let hideDelay: TimeInterval = 0.4

    weak var target: (any EdgeRevealTarget)?

    /// The user keeps the panel out: it stays where it is until a click on the tab, or until
    /// there is no panel any more.
    private(set) var isKept = false {
        didSet {
            if isKept != oldValue { onKeptChanged?(isKept) }
        }
    }

    /// Told when `isKept` changes, after it has.
    var onKeptChanged: ((Bool) -> Void)?

    /// Whether there is a panel at all. It is not there with the crop tool on: whatever was kept
    /// is let go, and nothing comes out until it is there again.
    var isAvailable = true {
        didSet {
            guard isAvailable != oldValue, !isAvailable else { return }
            cancelShowing()
            cancelHiding()
            isKept = false
            isSuppressed = false
            if target?.isPanelShown == true { target?.setPanel(shown: false) }
        }
    }

    private let scheduler: any Scheduler
    private var zone = Zone.away
    /// The panel was put away by a click while the pointer is on the tab: it does not come out
    /// again until the pointer has left the tab.
    private var isSuppressed = false
    private var showing: ScheduledWork?
    private var hiding: ScheduledWork?

    init(scheduler: any Scheduler) {
        self.scheduler = scheduler
    }

    // MARK: What the pointer does

    /// The pointer is at `zone` now. It is told for every move of the mouse, and does nothing
    /// when the zone is the same.
    func pointerMoved(to zone: Zone) {
        guard zone != self.zone else {
            // A pointer that has rested on the tab while the panel could not come out, because a
            // Copy or a drag was going on, brings it out with its next move.
            if zone == .tab { showSoon() }
            return
        }
        self.zone = zone
        switch zone {
        case .away:
            isSuppressed = false
            cancelShowing()
            hideSoon()
        case .tab:
            cancelHiding()
            showSoon()
        case .panel:
            cancelShowing()
            cancelHiding()
        }
    }

    /// The panel was put away by something other than the pointer or the tab: a panel that is
    /// not out is not kept.
    func panelDidClose() {
        cancelHiding()
        isKept = false
    }

    /// A click on the tab: the panel is kept out, or, when it was, let go.
    func tabClicked() {
        cancelShowing()
        cancelHiding()
        guard let target else { return }
        if isKept {
            isKept = false
            // The pointer is on the tab, which would bring the panel out again.
            isSuppressed = true
            target.setPanel(shown: false)
        } else if isAvailable {
            target.setPanel(shown: true)
            isKept = target.isPanelShown
        }
    }

    // MARK: Time

    private func showSoon() {
        guard isAvailable, !isSuppressed, showing == nil, let target, !target.isPanelShown,
            target.canShowPanel
        else { return }
        showing = scheduler.schedule(after: Self.showDelay) { [weak self] in self?.show() }
    }

    private func show() {
        showing = nil
        guard isAvailable, !isSuppressed, zone == .tab, let target, target.canShowPanel else {
            return
        }
        target.setPanel(shown: true)
    }

    private func hideSoon() {
        guard !isKept, hiding == nil, let target, target.isPanelShown else { return }
        hiding = scheduler.schedule(after: Self.hideDelay) { [weak self] in self?.hide() }
    }

    private func hide() {
        hiding = nil
        guard !isKept, zone == .away, let target, target.isPanelShown else { return }
        // Something is being typed in the panel: it goes when that is over.
        if target.isPanelHeld {
            hideSoon()
            return
        }
        target.setPanel(shown: false)
    }

    private func cancelShowing() {
        showing?.cancel()
        showing = nil
    }

    private func cancelHiding() {
        hiding?.cancel()
        hiding = nil
    }
}
