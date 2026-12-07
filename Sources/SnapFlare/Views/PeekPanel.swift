import AppKit

/// The window of the preview. See F-013 "空格预览" and ADR-034.
///
/// It is the window of the drawer made again: it floats over the windows of other apps without
/// taking the keyboard or the front place from the app the user is working in, is on the space
/// that is in front when it comes up and over a full-screen app, and is transparent, so that
/// what is seen is `PeekPictureView`, with its round corners, and the shadow follows their shape.
/// The keys of the preview are the drawer's (hot keys), not this window's; the wheel is all the
/// window listens to.
final class PeekPanel: NSPanel, PeekPanelDriving {
    private let pictureView = PeekPictureView()

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = DrawerPanel.drawerLevel
        hidesOnDeactivate = false
        // The preview fades itself, and the system must not add its own.
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isMovable = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        contentView = pictureView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: PeekPanelDriving

    var isShown: Bool { isVisible }

    func set(_ picture: CGImage, layout: PeekGeometry.Layout) {
        pictureView.show(picture, layout: layout)
        setFrame(layout.frame, display: true)
        invalidateShadow()
    }

    func orderIn(alpha: CGFloat) {
        alphaValue = alpha
        orderFrontRegardless()
    }

    func fade(to alpha: CGFloat, duration: TimeInterval, completion: (@MainActor () -> Void)?) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = alpha
        } completionHandler: {
            // AppKit calls this on the main thread.
            MainActor.assumeIsolated { completion?() }
        }
    }

    func orderOut() {
        orderOut(nil)
        pictureView.clear()
    }
}
