import AppKit
import QuartzCore

/// Calls a handler once for every frame that a display draws, for as long as it runs. The card of
/// the permission guide follows the window of System Settings with it (F-017); a test moves the
/// frames by hand.
@MainActor
protocol FrameTicker: AnyObject {
    func start(_ handler: @escaping @MainActor () -> Void)
    func stop()
}

/// The ticker of the app: the display link of the main screen (macOS 14 and later), added to the
/// main run loop in the common modes, so that it keeps going while a menu is open or the pointer
/// is tracked. It runs only between `start` and `stop`; with nothing to follow, nothing runs.
@MainActor
final class DisplayLinkTicker: NSObject, FrameTicker {
    private var link: CADisplayLink?
    private var handler: (@MainActor () -> Void)?
    private let preferred: Float

    /// - Parameter preferred: the frame rate to aim for; a decorative flow needs less than the
    ///   pointer-following guide, so it can ask for 60 and halve its redraw cost.
    init(preferred: Float = 120) {
        self.preferred = preferred
        super.init()
    }

    func start(_ handler: @escaping @MainActor () -> Void) {
        stop()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        self.handler = handler
        let link = screen.displayLink(target: self, selector: #selector(fired(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: 30, maximum: 120, preferred: preferred)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        handler = nil
    }

    @objc private func fired(_ link: CADisplayLink) {
        handler?()
    }
}
