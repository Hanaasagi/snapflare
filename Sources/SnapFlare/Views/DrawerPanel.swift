import AppKit

/// The window of the drawer. See F-013 (TD-7), and the probes of M8.0 that found each setting.
///
/// It floats over the windows of other apps without taking the keyboard or the front place from
/// the app the user is working in: the keys of the drawer come through hot keys, not through this
/// window. It is on the space that is in front when it comes up, and over a full-screen app. It
/// is transparent: what is seen is the glass, or the material and the border, of
/// `DrawerContentView`, and the shadow follows their shape. The glass keeps the shadow: without
/// it a light glass over a light window has no edge to be seen by (ADR-047).
///
/// The content is put in after the window is made, because the content follows the controller
/// that drives this window: `contentView = DrawerContentView(…)`.
final class DrawerPanel: NSPanel, DrawerPanelDriving {
    /// Where the drawer is in the order of windows: above the other apps' windows and below the
    /// Dock, so that a Dock that comes out of hiding is drawn over the drawer, not under it.
    static let drawerLevel = NSWindow.Level.floating

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = Self.drawerLevel
        hidesOnDeactivate = false
        // The drawer animates itself, and the system must not add its own.
        animationBehavior = .none
        // The tiles follow the pointer without a press.
        acceptsMouseMovedEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isMovable = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        title = DrawerText.accessibilityLabel(locale: .current)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: DrawerPanelDriving

    var isShown: Bool { isVisible }

    func place(at frame: CGRect) {
        setFrame(frame, display: true)
        invalidateShadow()
    }

    func show(at frame: CGRect, alpha: CGFloat) {
        setFrame(frame, display: false)
        alphaValue = alpha
        orderFrontRegardless()
    }

    func animate(
        to frame: CGRect, alpha: CGFloat?, step: DrawerMotion.Step,
        completion: (@MainActor () -> Void)?
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = step.frameDuration
            context.timingFunction = Self.timing(for: step.curve)
            animator().setFrame(frame, display: true)
        } completionHandler: {
            // AppKit calls this on the main thread.
            MainActor.assumeIsolated { completion?() }
        }
        if let alpha {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = step.fadeDuration
                context.timingFunction = Self.timing(for: step.curve)
                animator().alphaValue = alpha
            }
        }
    }

    func hide() {
        orderOut(nil)
    }

    /// The timing function of a curve.
    static func timing(for curve: DrawerMotion.Curve) -> CAMediaTimingFunction {
        switch curve {
        case .rise: CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        case .easeIn: CAMediaTimingFunction(name: .easeIn)
        case .easeOut: CAMediaTimingFunction(name: .easeOut)
        }
    }
}
