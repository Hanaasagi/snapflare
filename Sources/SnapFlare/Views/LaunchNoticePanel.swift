import AppKit
import SwiftUI

/// What the controller of the notice does to its window. A protocol, so that a test can watch it
/// and finish the fades by hand; `LaunchNoticePanel` is the real one.
@MainActor
protocol LaunchNoticePanelDriving: AnyObject {
    /// How large the notice is when it says `text`.
    func size(saying text: String) -> CGSize
    /// Puts the notice on screen at `frame`, saying `text`, `alpha` opaque, with no animation.
    func orderIn(saying text: String, at frame: CGRect, alpha: CGFloat)
    /// Takes the window to `alpha` in `duration` seconds. `completion` is called when the fade
    /// ends, or is cut short by another.
    func fade(to alpha: CGFloat, duration: TimeInterval, completion: (@MainActor () -> Void)?)
    /// Takes the notice off the screen and lets go of what it showed.
    func orderOut()
}

/// The window of the notice that says SnapFlare is running. See F-015.
///
/// It has to appear without taking anything from the user: not the keyboard, not the front place
/// from the app they are working in, and not a click. So it is a panel that does not activate the
/// app, can be neither the key window nor the main one, and lets the mouse through. It is on every
/// space, because the notice is for wherever the user is, and over full-screen apps. It is
/// transparent: what is seen is `LaunchNoticeView`, and the shadow follows its shape. It does not
/// use the private space the thumbnails use: it is a public panel at the floating level.
final class LaunchNoticePanel: NSPanel, LaunchNoticePanelDriving {
    private var host: NSHostingView<LaunchNoticeView>?

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: true)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        // The controller fades the notice itself, and the system must not add its own.
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        isMovable = false
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: LaunchNoticePanelDriving

    func size(saying text: String) -> CGSize {
        hosting(saying: text).fittingSize
    }

    func orderIn(saying text: String, at frame: CGRect, alpha: CGFloat) {
        _ = hosting(saying: text)
        setFrame(frame, display: true)
        invalidateShadow()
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
        contentView = nil
        host = nil
    }

    /// The view that shows `text`, put in the window when it is not there yet.
    private func hosting(saying text: String) -> NSHostingView<LaunchNoticeView> {
        if let host, host.rootView.text == text { return host }
        let view = NSHostingView(rootView: LaunchNoticeView(text: text))
        host = view
        contentView = view
        return view
    }
}
