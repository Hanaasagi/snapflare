import AppKit

/// What the window controller does to the window of the preview. A protocol, so that a test can
/// watch it and finish the fades by hand; `PeekPanel` is the real one.
@MainActor
protocol PeekPanelDriving: AnyObject {
    /// Whether the window is on screen.
    var isShown: Bool { get }
    /// Puts `picture` in the window, which takes the place and size of `layout.frame` at once.
    func set(_ picture: CGImage, layout: PeekGeometry.Layout)
    /// Puts the window on screen, `alpha` opaque, with no animation.
    func orderIn(alpha: CGFloat)
    /// Takes the window to `alpha` in `duration` seconds. `completion` is called when the fade
    /// ends, or is cut short by another.
    func fade(to alpha: CGFloat, duration: TimeInterval, completion: (@MainActor () -> Void)?)
    /// Takes the window off the screen and lets go of the picture.
    func orderOut()
}

/// Puts the preview on screen and takes it away: it fades in and out, and moves from one picture
/// to the next without a fade. It is the `DrawerPeeking` of `DrawerController`, which says what
/// and where. See F-013 "空格预览".
///
/// A fade that is cut short by another ends at once, and its end must not act on what the newer
/// one is doing: a preview that comes back while it fades out would otherwise be taken off the
/// screen at the end of the fade. `generation` tells the fades apart.
@MainActor
final class PeekWindowController: DrawerPeeking {
    /// How long the preview takes to come, and to go.
    static let fadeIn: TimeInterval = 0.12
    static let fadeOut: TimeInterval = 0.1

    private let panel: any PeekPanelDriving
    private let reduceMotion: @MainActor () -> Bool
    private var generation = 0
    private var isFadingOut = false

    /// - Parameter reduceMotion: Whether the user asked the system for less motion, asked for
    ///   each time: the preview then comes and goes without a fade.
    init(panel: any PeekPanelDriving, reduceMotion: @escaping @MainActor () -> Bool) {
        self.panel = panel
        self.reduceMotion = reduceMotion
    }

    func show(_ picture: CGImage, layout: PeekGeometry.Layout) {
        panel.set(picture, layout: layout)
        if !panel.isShown {
            generation += 1
            let fades = !reduceMotion()
            panel.orderIn(alpha: fades ? 0 : 1)
            if fades { panel.fade(to: 1, duration: Self.fadeIn, completion: nil) }
        } else if isFadingOut {
            // Called back from where it is, and the end of the fade out is no longer wanted.
            generation += 1
            isFadingOut = false
            panel.fade(to: 1, duration: Self.fadeIn, completion: nil)
        }
    }

    func hide() {
        guard panel.isShown, !isFadingOut else { return }
        generation += 1
        guard !reduceMotion() else {
            panel.orderOut()
            return
        }
        isFadingOut = true
        let current = generation
        panel.fade(to: 0, duration: Self.fadeOut) { [weak self] in
            guard let self, generation == current else { return }
            isFadingOut = false
            panel.orderOut()
        }
    }
}
