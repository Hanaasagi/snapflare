import AppKit

/// Shows the notice that says SnapFlare is running, and takes it away again. See F-015.
///
/// With no icon in the menu bar and no window at launch, the app would start without a sign that
/// it did. The notice is that sign: it comes at the top of the display the mouse is on, fades in,
/// stays, and fades out, in `duration` seconds in all, and VoiceOver reads it out. With Reduce
/// Motion on it comes and goes without a fade.
///
/// A notice that comes while another is still on starts over, and the end of the old one's fade
/// must not take the new one off the screen: `generation` tells them apart, as in
/// `PeekWindowController`.
@MainActor
final class LaunchNoticeController {
    /// How long the notice is on screen in all, in seconds, from the first of its fade in to the
    /// end of its fade out.
    static let duration: TimeInterval = 2.5
    static let fadeIn: TimeInterval = 0.15
    static let fadeOut: TimeInterval = 0.25

    /// A display, as plain values: the frame in which the mouse is found, and the part of it that
    /// is not taken by the menu bar or the Dock.
    struct Display: Equatable {
        var frame: CGRect
        var visibleFrame: CGRect
    }

    private let panel: any LaunchNoticePanelDriving
    private let scheduler: any Scheduler
    private let text: @MainActor () -> String
    private let displays: @MainActor () -> [Display]
    private let mouse: @MainActor () -> CGPoint
    private let reduceMotion: @MainActor () -> Bool
    private let announce: @MainActor (String) -> Void

    private var generation = 0
    private var pending: ScheduledWork?

    /// - Parameters:
    ///   - text: The line to say, asked for each time, so that a change of language is followed.
    ///   - displays: The displays, asked for each time.
    ///   - mouse: Where the mouse is, in the coordinates of `displays`.
    ///   - reduceMotion: Whether the user asked the system for less motion.
    ///   - announce: Reads `text` out for those who do not see it.
    init(
        panel: any LaunchNoticePanelDriving, scheduler: any Scheduler,
        text: @escaping @MainActor () -> String,
        displays: @escaping @MainActor () -> [Display],
        mouse: @escaping @MainActor () -> CGPoint,
        reduceMotion: @escaping @MainActor () -> Bool,
        announce: @escaping @MainActor (String) -> Void
    ) {
        self.panel = panel
        self.scheduler = scheduler
        self.text = text
        self.displays = displays
        self.mouse = mouse
        self.reduceMotion = reduceMotion
        self.announce = announce
    }

    /// Puts the notice on screen. With no display to put it on, it says nothing.
    func show() {
        let displays = displays()
        guard
            let index = LaunchNoticeGeometry.displayIndex(
                containing: mouse(), in: displays.map(\.frame))
        else { return }
        let line = text()
        let frame = LaunchNoticeGeometry.frame(
            of: panel.size(saying: line), in: displays[index].visibleFrame)

        generation += 1
        let current = generation
        pending?.cancel()
        let fades = !reduceMotion()
        panel.orderIn(saying: line, at: frame, alpha: fades ? 0 : 1)
        if fades { panel.fade(to: 1, duration: Self.fadeIn, completion: nil) }
        announce(line)

        let stay = fades ? Self.duration - Self.fadeOut : Self.duration
        pending = scheduler.schedule(after: stay) { [weak self] in
            guard let self, generation == current else { return }
            guard fades else {
                panel.orderOut()
                return
            }
            panel.fade(to: 0, duration: Self.fadeOut) { [weak self] in
                guard let self, generation == current else { return }
                panel.orderOut()
            }
        }
    }

    // MARK: The app

    /// The controller of the app: the real window, the main run loop's clock, the displays and the
    /// mouse of the system, the user's language, and VoiceOver.
    static func live() -> LaunchNoticeController {
        LaunchNoticeController(
            panel: LaunchNoticePanel(), scheduler: MainScheduler(),
            text: { LaunchNoticeText.running(locale: .current) },
            displays: {
                NSScreen.screens.map { Display(frame: $0.frame, visibleFrame: $0.visibleFrame) }
            },
            mouse: { NSEvent.mouseLocation },
            reduceMotion: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
            announce: { line in
                NSAccessibility.post(
                    element: NSApp as Any, notification: .announcementRequested,
                    userInfo: [
                        .announcement: line,
                        .priority: NSAccessibilityPriorityLevel.high.rawValue,
                    ])
            })
    }
}
