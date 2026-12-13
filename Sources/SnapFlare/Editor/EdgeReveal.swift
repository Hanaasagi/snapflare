import Foundation

/// What `EdgeReveal` brings up and puts away: the handle at the right edge of the window and the
/// panel of the decoration that comes out by it, as the editor window sees them.
@MainActor
protocol EdgeRevealTarget: AnyObject {
    /// Whether the panel is out.
    var isPanelShown: Bool { get }
    /// Whether the handle may come up and the panel may come out at this moment: not while Copy
    /// or Save is going on, nor while the mouse is dragging something.
    var canShowPanel: Bool { get }
    /// Whether the user is in the middle of something for the panel, a number that is being typed
    /// or a color that is being chosen, which a panel that went away would take from them.
    var isPanelHeld: Bool { get }
    /// Brings the handle up from the edge, or puts it down.
    func setHandle(raised: Bool)
    /// Brings the panel out, or puts it away.
    func setPanel(shown: Bool)
}

/// When the handle comes up at the right edge of the window, and when the panel of the decoration
/// comes out by it and goes back (F-005, M10.3). It is the whole of the interaction that is not
/// drawing: where the pointer is, how long it has been there, and a click on the handle.
///
/// The pointer at the edge brings the handle up after `showDelay`, so that a pointer that only
/// crosses the edge on its way somewhere else does not. The pointer does not bring the panel out:
/// a click on the handle does, and the handle goes down as the panel comes out, because the panel
/// is a rectangle with no handle at its side. A panel that is out goes back `hideDelay` after the
/// pointer has left it, so that a pointer that strays out for a moment finds it still there, and
/// a handle that was brought up and not clicked goes down in the same time after the pointer has
/// left the edge. A click on the handle of a panel that is out, which only VoiceOver and the
/// keyboard can make, puts the panel away.
///
/// The time comes from a `Scheduler`, so a test moves a clock by hand; what the pointer does and
/// what the handle and the panel are come in as calls and go out as calls on the `target`.
@MainActor
final class EdgeReveal {
    /// Where the pointer is, as far as this goes.
    enum Zone: Equatable, Sendable {
        /// Not at the edge, and not on the handle or the panel.
        case away
        /// In the strip along the right edge of the window, where the handle comes up from.
        case edge
        /// On the handle: on the lens that is up, at the right edge of the window.
        ///
        /// PARKED (handle beside the open panel): the lens on the left of the panel that is out was
        /// this zone too. The editor does not say so any more, for there is no lens there; this
        /// model still takes it, and keeps the panel while the pointer is on it.
        case handle
        /// On the panel that is out.
        case panel
    }

    /// How long the pointer has to be at the edge before the handle comes up.
    static let showDelay: TimeInterval = 0.1
    /// How long the pointer has to be away before the handle goes down and the panel goes back.
    static let hideDelay: TimeInterval = 0.3

    weak var target: (any EdgeRevealTarget)?

    /// Whether the pointer, or a click, has brought the handle up. It stays so while the panel is
    /// out, which has the handle under it and down, and goes with the panel.
    private(set) var isHandleRaised = false

    /// Whether there is a panel at all. It is not there with the crop tool on: the handle goes
    /// down and the panel goes back, and nothing comes up until it is there again.
    var isAvailable = true {
        didSet {
            guard isAvailable != oldValue, !isAvailable else { return }
            cancelRaising()
            cancelLowering()
            lowerHandle()
            if target?.isPanelShown == true { target?.setPanel(shown: false) }
        }
    }

    private let scheduler: any Scheduler
    private var zone = Zone.away
    private var raising: ScheduledWork?
    private var lowering: ScheduledWork?

    init(scheduler: any Scheduler) {
        self.scheduler = scheduler
    }

    // MARK: What the pointer does

    /// The pointer is at `zone` now. It is told for every move of the mouse, and does nothing
    /// when the zone is the same.
    func pointerMoved(to zone: Zone) {
        guard zone != self.zone else {
            // A pointer that has rested at the edge while the handle could not come up, because
            // a Copy or a drag was going on, brings it up with its next move.
            if zone == .edge || zone == .handle { raiseSoon() }
            return
        }
        self.zone = zone
        switch zone {
        case .away:
            cancelRaising()
            lowerSoon()
        case .edge, .handle:
            cancelLowering()
            raiseSoon()
        case .panel:
            cancelRaising()
            cancelLowering()
        }
    }

    /// A click on the handle: the panel comes out, or, when it is out, goes back, which is for
    /// VoiceOver and the keyboard, the handle being under the panel for the pointer. A key or
    /// VoiceOver does this with no pointer at the edge at all.
    func handleClicked() {
        cancelRaising()
        cancelLowering()
        guard let target else { return }
        if target.isPanelShown {
            target.setPanel(shown: false)
            lowerHandle()
        } else if isAvailable, target.canShowPanel {
            raiseHandle()
            target.setPanel(shown: true)
        }
    }

    /// The panel is not out any more, whoever put it away: the handle goes down with it, and the
    /// pointer is somewhere that the next move of the mouse tells.
    func panelDidClose() {
        cancelLowering()
        cancelRaising()
        lowerHandle()
        zone = .away
    }

    // MARK: Time

    private func raiseSoon() {
        guard isAvailable, !isHandleRaised, raising == nil, let target, !target.isPanelShown,
            target.canShowPanel
        else { return }
        raising = scheduler.schedule(after: Self.showDelay) { [weak self] in self?.raiseNow() }
    }

    private func raiseNow() {
        raising = nil
        guard isAvailable, zone == .edge || zone == .handle, let target, !target.isPanelShown,
            target.canShowPanel
        else { return }
        raiseHandle()
    }

    private func lowerSoon() {
        guard lowering == nil, let target, isHandleRaised || target.isPanelShown else { return }
        lowering = scheduler.schedule(after: Self.hideDelay) { [weak self] in self?.lowerNow() }
    }

    private func lowerNow() {
        lowering = nil
        guard zone == .away, let target else { return }
        if target.isPanelShown {
            // Something is being typed in the panel, or a color is being chosen for it: it goes
            // when that is over.
            if target.isPanelHeld {
                lowerSoon()
                return
            }
            target.setPanel(shown: false)
        }
        lowerHandle()
    }

    private func raiseHandle() {
        guard !isHandleRaised else { return }
        isHandleRaised = true
        target?.setHandle(raised: true)
    }

    private func lowerHandle() {
        guard isHandleRaised else { return }
        isHandleRaised = false
        target?.setHandle(raised: false)
    }

    private func cancelRaising() {
        raising?.cancel()
        raising = nil
    }

    private func cancelLowering() {
        lowering?.cancel()
        lowering = nil
    }
}
