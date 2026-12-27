import AppKit

/// Shows the notice that says SnapFlare is running, and takes it away again (F-015); a second copy
/// of the app uses it too, with a line of hint and a longer stay, to say it quits (F-018).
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
    private let hint: @MainActor () -> String?
    private let duration: TimeInterval
    private let displays: @MainActor () -> [Display]
    private let mouse: @MainActor () -> CGPoint
    private let reduceMotion: @MainActor () -> Bool
    private let announce: @MainActor (String) -> Void

    private var generation = 0
    private var pending: ScheduledWork?

    /// - Parameters:
    ///   - text: The line to say, asked for each time, so that a change of language is followed.
    ///   - hint: A smaller line under it; none by default.
    ///   - duration: How long the notice is on screen in all; `LaunchNoticeController.duration`
    ///     by default.
    ///   - displays: The displays, asked for each time.
    ///   - mouse: Where the mouse is, in the coordinates of `displays`.
    ///   - reduceMotion: Whether the user asked the system for less motion.
    ///   - announce: Reads `text` out for those who do not see it.
    init(
        panel: any LaunchNoticePanelDriving, scheduler: any Scheduler,
        text: @escaping @MainActor () -> String,
        hint: @escaping @MainActor () -> String? = { nil },
        duration: TimeInterval = LaunchNoticeController.duration,
        displays: @escaping @MainActor () -> [Display],
        mouse: @escaping @MainActor () -> CGPoint,
        reduceMotion: @escaping @MainActor () -> Bool,
        announce: @escaping @MainActor (String) -> Void
    ) {
        self.panel = panel
        self.scheduler = scheduler
        self.text = text
        self.hint = hint
        self.duration = duration
        self.displays = displays
        self.mouse = mouse
        self.reduceMotion = reduceMotion
        self.announce = announce
    }

    /// Puts the notice on screen. With no display to put it on, it says nothing. `onGone` is
    /// called when the notice is off the screen again, unless another notice came in its place;
    /// with no display it is called at once, for nobody should wait for a notice that never came.
    func show(onGone: (@MainActor () -> Void)? = nil) {
        let displays = displays()
        guard
            let index = LaunchNoticeGeometry.displayIndex(
                containing: mouse(), in: displays.map(\.frame))
        else {
            onGone?()
            return
        }
        let line = text()
        let subline = hint()
        let frame = LaunchNoticeGeometry.frame(
            of: panel.size(saying: line, hint: subline), in: displays[index].visibleFrame)

        generation += 1
        let current = generation
        pending?.cancel()
        let fades = !reduceMotion()
        panel.orderIn(saying: line, hint: subline, at: frame, alpha: fades ? 0 : 1)
        if fades { panel.fade(to: 1, duration: Self.fadeIn, completion: nil) }
        announce(LaunchNoticeText.spoken(line, hint: subline))

        let stay = fades ? duration - Self.fadeOut : duration
        pending = scheduler.schedule(after: stay) { [weak self] in
            guard let self, generation == current else { return }
            guard fades else {
                panel.orderOut()
                onGone?()
                return
            }
            panel.fade(to: 0, duration: Self.fadeOut) { [weak self] in
                guard let self, generation == current else { return }
                panel.orderOut()
                onGone?()
            }
        }
    }

    // MARK: The app

    /// How long the notice of a second copy is on screen: long enough to read two lines, and to
    /// look up from what the user was doing.
    static let alreadyRunningDuration: TimeInterval = 4

    /// The controller of the app: the real window, the main run loop's clock, the displays and the
    /// mouse of the system, the user's language, and VoiceOver.
    static func live() -> LaunchNoticeController {
        LaunchNoticeController(
            panel: LaunchNoticePanel(), scheduler: MainScheduler(),
            text: { LaunchNoticeText.running(locale: LanguageStore.shared.snapshot.uiLocale) },
            displays: Self.systemDisplays, mouse: { NSEvent.mouseLocation },
            reduceMotion: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
            announce: Self.announceToVoiceOver)
    }

    /// The controller of a second copy of the app, which says that another one is running and
    /// what to do about it (F-018), for `alreadyRunningDuration` seconds, with the number of the
    /// process of the copy that runs when `holder` is known. Every part is the system's, unless a
    /// test gives its own.
    static func alreadyRunning(
        holder: Int32? = nil,
        panel: any LaunchNoticePanelDriving = LaunchNoticePanel(),
        scheduler: any Scheduler = MainScheduler(),
        locale: @escaping @MainActor () -> Locale = { .current },
        displays: @escaping @MainActor () -> [Display] = LaunchNoticeController.systemDisplays,
        mouse: @escaping @MainActor () -> CGPoint = { NSEvent.mouseLocation },
        reduceMotion: @escaping @MainActor () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        },
        announce: @escaping @MainActor (String) -> Void = LaunchNoticeController.announceToVoiceOver
    ) -> LaunchNoticeController {
        LaunchNoticeController(
            panel: panel, scheduler: scheduler,
            text: { LaunchNoticeText.alreadyRunning(locale: locale(), holder: holder).title },
            hint: { LaunchNoticeText.alreadyRunning(locale: locale(), holder: holder).hint },
            duration: alreadyRunningDuration,
            displays: displays, mouse: mouse, reduceMotion: reduceMotion, announce: announce)
    }

    static func systemDisplays() -> [Display] {
        NSScreen.screens.map { Display(frame: $0.frame, visibleFrame: $0.visibleFrame) }
    }

    static func announceToVoiceOver(_ line: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [
                .announcement: line,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }
}
