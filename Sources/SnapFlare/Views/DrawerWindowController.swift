import AppKit

/// What the window controller does to the window of the drawer. A protocol, so that a test can
/// watch it and finish the animations by hand; `DrawerPanel` is the real one.
@MainActor
protocol DrawerPanelDriving: AnyObject {
    /// Whether the window is on screen.
    var isShown: Bool { get }
    /// Moves the window to `frame` at once.
    func place(at frame: CGRect)
    /// Puts the window on screen at `frame`, `alpha` opaque, without any animation.
    func show(at frame: CGRect, alpha: CGFloat)
    /// Takes the window to `frame` and to `alpha` (when there is one), as `step` says.
    /// `completion` is called when the movement ends, or is cut short by another.
    func animate(
        to frame: CGRect, alpha: CGFloat?, step: DrawerMotion.Step,
        completion: (@MainActor () -> Void)?)
    /// Takes the window off the screen.
    func hide()
    /// Whether mouse events go through the window to what lies under it.
    var ignoresMouseEvents: Bool { get set }
}

/// Puts the drawer on screen and takes it away, and moves it when its size changes. It is the
/// `DrawerWindowing` of `DrawerController`, which says where and when. See F-013 "动画".
///
/// A move that is cut short by another ends at once, and its end must not act on what the newer
/// move is doing: a drawer that is called back while it falls would otherwise be hidden at the
/// end of the fall. `generation` tells the moves apart.
@MainActor
final class DrawerWindowController: DrawerWindowing {
    private let panel: any DrawerPanelDriving
    private let reduceMotion: @MainActor () -> Bool
    private var generation = 0
    /// Where the drawer rests, which is where it is going while it rises or is resized.
    private var resting = CGRect.zero

    /// - Parameter reduceMotion: Whether the user asked the system for less motion, asked for
    ///   each move.
    init(panel: any DrawerPanelDriving, reduceMotion: @escaping @MainActor () -> Bool) {
        self.panel = panel
        self.reduceMotion = reduceMotion
    }

    func rise(to frame: CGRect) {
        generation += 1
        resting = frame
        // A drawer that stepped aside for a drag takes the mouse again.
        panel.ignoresMouseEvents = false
        // A drawer that is still going down is called back from where it is.
        if !panel.isShown {
            panel.show(
                at: DrawerMotion.offstage(frame, reduceMotion: reduceMotion()), alpha: 0)
        }
        panel.animate(to: frame, alpha: 1, step: DrawerMotion.rise, completion: nil)
    }

    func resize(to frame: CGRect) {
        guard panel.isShown else { return }
        resting = frame
        if reduceMotion() {
            panel.place(at: frame)
        } else {
            panel.animate(to: frame, alpha: nil, step: DrawerMotion.resize, completion: nil)
        }
    }

    /// Makes room for a drag that began on the drawer: it sinks and fades as it does when it
    /// falls, but stays on screen, because its window is where the drag comes from and closing it
    /// could end the drag, and the mouse goes through it, so that it does not stand between the
    /// drag and what the drag is dropped on. `rise` brings it back, `fall` takes it away.
    func stepAside() {
        guard panel.isShown else { return }
        // A fall that is still going on must not hide the window when it ends.
        generation += 1
        panel.ignoresMouseEvents = true
        panel.animate(
            to: DrawerMotion.offstage(resting, reduceMotion: reduceMotion()), alpha: 0,
            step: DrawerMotion.away, completion: nil)
    }

    func fall() {
        guard panel.isShown else { return }
        generation += 1
        let current = generation
        panel.animate(
            to: DrawerMotion.offstage(resting, reduceMotion: reduceMotion()), alpha: 0,
            step: DrawerMotion.fall
        ) { [weak self] in
            guard let self, generation == current else { return }
            panel.hide()
        }
    }
}
