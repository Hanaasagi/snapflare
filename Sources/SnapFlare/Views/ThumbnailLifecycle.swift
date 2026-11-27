/// The life of the one thumbnail on screen, as a state machine.
///
/// It owns no window and no timer. The controller reports what happened and gets back what it has
/// to do, which keeps the rules of F-004 "停留与计时" and "一次一个与替换" testable with plain
/// values.
struct ThumbnailLifecycle {
    enum Phase: Equatable {
        case hidden
        /// On screen. The countdown runs unless the cursor or a drag holds the thumbnail.
        case visible
        /// Sliding out. The cursor can no longer call it back.
        case closing
    }

    enum Event: Equatable {
        /// A thumbnail was put on screen. `cursorInside`: the cursor is already over it.
        case appeared(cursorInside: Bool)
        case cursorEntered
        case cursorExited
        /// The press on the thumbnail turned into a drag.
        case dragBegan
        /// The drag ended. `accepted`: the destination took the copy. `cursorInside`: the cursor
        /// is over the thumbnail now.
        case dragEnded(accepted: Bool, cursorInside: Bool)
        /// The countdown ran out.
        case timerFired
        case closeClicked
        /// The pin button was clicked (F-105).
        case pinClicked
        /// The slide-out animation finished.
        case slideOutFinished
        /// A newer screenshot is waiting to be shown.
        case shotStaged
        /// Displays were plugged, unplugged or reconfigured.
        case displaysChanged
        /// Something wants the screen to itself, such as the selection overlay. The thumbnail
        /// goes at once, with no slide-out.
        case dismissRequested
    }

    enum Effect: Equatable {
        /// Start the countdown, from its full length.
        case startTimer
        case cancelTimer
        case slideOut
        /// Take the thumbnail off the screen without animation. Also the last step of a slide-out,
        /// so the window is closed in one place only.
        case closeNow
        /// Hand the screenshot to a pin, which grows from where the thumbnail is (F-105). The
        /// thumbnail goes without a slide-out: the effect comes before `closeNow`.
        case handOffToPin
        /// Show the screenshot that was waiting; the latest one wins.
        case showStaged
    }

    /// How long the thumbnail stays when nothing holds it.
    static let dwell: Duration = .seconds(4)

    private(set) var phase = Phase.hidden
    private(set) var isHovering = false
    private(set) var isDragging = false
    /// A screenshot was taken during the drag and waits for it to end.
    private var hasStagedShot = false
    /// The thumbnail has to go at once but a drag holds it; it goes when the drag ends.
    private var closeAfterDrag = false

    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .appeared(let cursorInside): appeared(cursorInside: cursorInside)
        case .cursorEntered: cursorMoved(inside: true)
        case .cursorExited: cursorMoved(inside: false)
        case .dragBegan: dragBegan()
        case .dragEnded(let accepted, let cursorInside):
            dragEnded(accepted: accepted, cursorInside: cursorInside)
        case .timerFired: timerFired()
        case .closeClicked: closeClicked()
        case .pinClicked: pinClicked()
        case .slideOutFinished: slideOutFinished()
        case .shotStaged: shotStaged()
        case .displaysChanged, .dismissRequested: closeAtOnce()
        }
    }

    private mutating func appeared(cursorInside: Bool) -> [Effect] {
        hide()
        phase = .visible
        isHovering = cursorInside
        return cursorInside ? [] : [.startTimer]
    }

    private mutating func cursorMoved(inside: Bool) -> [Effect] {
        guard phase == .visible else { return [] }
        isHovering = inside
        // A drag holds the thumbnail anyway; its end decides what happens to the countdown.
        guard !isDragging else { return [] }
        return inside ? [.cancelTimer] : [.startTimer]
    }

    private mutating func dragBegan() -> [Effect] {
        guard phase == .visible else { return [] }
        isDragging = true
        return [.cancelTimer]
    }

    private mutating func dragEnded(accepted: Bool, cursorInside: Bool) -> [Effect] {
        guard phase == .visible else { return [] }
        let showsStaged = hasStagedShot
        let closes = accepted || showsStaged || closeAfterDrag
        isDragging = false
        isHovering = cursorInside
        guard closes else { return cursorInside ? [] : [.startTimer] }
        hide()
        return showsStaged ? [.closeNow, .showStaged] : [.closeNow]
    }

    private mutating func timerFired() -> [Effect] {
        // A countdown that was cancelled can still fire once; it must not close a held thumbnail.
        guard phase == .visible, !isHovering, !isDragging else { return [] }
        phase = .closing
        return [.slideOut]
    }

    private mutating func closeClicked() -> [Effect] {
        guard phase == .visible else { return [] }
        phase = .closing
        return [.cancelTimer, .slideOut]
    }

    /// A click on the pin button hands the thumbnail over at once. A drag holds the thumbnail, and
    /// a thumbnail that is sliding out cannot be called back.
    private mutating func pinClicked() -> [Effect] {
        guard phase == .visible, !isDragging else { return [] }
        hide()
        return [.cancelTimer, .handOffToPin, .closeNow]
    }

    private mutating func slideOutFinished() -> [Effect] {
        guard phase == .closing else { return [] }
        hide()
        return [.closeNow]
    }

    private mutating func shotStaged() -> [Effect] {
        switch phase {
        case .hidden:
            return [.showStaged]
        case .visible where isDragging:
            hasStagedShot = true
            return []
        case .visible:
            hide()
            return [.cancelTimer, .closeNow, .showStaged]
        case .closing:
            hide()
            return [.closeNow, .showStaged]
        }
    }

    /// A change of the displays and a request to dismiss end the same way: the thumbnail goes
    /// without the slide-out, but only after a drag in progress.
    private mutating func closeAtOnce() -> [Effect] {
        switch phase {
        case .hidden:
            return []
        case .visible where isDragging:
            closeAfterDrag = true
            return []
        case .visible:
            hide()
            return [.cancelTimer, .closeNow]
        case .closing:
            hide()
            return [.closeNow]
        }
    }

    private mutating func hide() {
        phase = .hidden
        isHovering = false
        isDragging = false
        hasStagedShot = false
        closeAfterDrag = false
    }
}
