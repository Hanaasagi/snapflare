import AppKit

/// The permission guide (F-017): a card that follows the window of System Settings and tells the
/// user what to do there, while the app waits for the permission.
///
/// It puts the pieces together and decides nothing that they do not: the version of macOS says
/// what the card offers (`PermissionGuideVersion`), the model says in which state it is
/// (`PermissionGuideModel`), the tracker says what the window of System Settings is doing
/// (`PermissionGuideTracker`), the geometry says where the card goes
/// (`PermissionGuideGeometry`), and the polling says when the permission is there
/// (`PermissionPolling`). Everything that touches the system comes in through `Environment`, so
/// that a test runs it with a script.
///
/// One guide at a time: `begin` while the guide is up takes the card back to its first state and
/// lines it up again. It runs only while the card exists, and stops at once when the user closes
/// it, when System Settings quits, when no window of System Settings turned up, and after
/// fifteen minutes. A card that has been closed does not come back until `begin` is called again.
@MainActor
final class PermissionGuideController {
    /// What the controller needs of the system.
    struct Environment {
        var version: PermissionGuideVersion
        var source: any SettingsWindowSource
        var ticker: any FrameTicker
        var scheduler: any Scheduler
        /// The time, in seconds, on a clock that does not go back.
        var clock: @MainActor () -> TimeInterval
        var displays: @MainActor () -> [PermissionGuideGeometry.Display]
        /// The height of the primary display, which turns the frames of the window server into those
        /// of the screen.
        var primaryHeight: @MainActor () -> CGFloat
        var locale: @MainActor () -> Locale
        /// How large the card is, without the band of its tip, for what it says.
        var measure: @MainActor (PermissionGuideModel.Step, PermissionGuideText.Card) -> CGSize
        var makePanel:
            @MainActor (PermissionGuideCardState, PermissionGuideActions) ->
                any PermissionGuidePanelDriving
        /// Asks whether the permission is there, in a process of its own (`PermissionPolling`).
        var ask: @MainActor () async -> Bool
        /// Opens SnapFlare again and quits this one; the user asked for it in D.
        var reopen: @MainActor () -> Void
        var announce: @MainActor (String) -> Void
        var appURL: URL
        var icon: NSImage
    }

    /// Why a guide ended.
    enum Ending: Equatable {
        /// The user closed the card.
        case closed
        /// The tracker ended it: no window, System Settings quit, or the time was up.
        case tracker(PermissionGuideTracker.CloseReason)
        /// `end()` was called.
        case stopped
    }

    /// How often the card is checked to be in front of the window of System Settings, in seconds.
    /// Raising System Settings puts its window over the card, and this puts it back; activating
    /// System Settings does it at once (`settingsWasActivated`).
    static let orderingInterval: TimeInterval = 0.25

    private let environment: Environment
    private var model: PermissionGuideModel
    private var tracker: PermissionGuideTracker?
    private var polling: PermissionPolling?
    private var ordering: ScheduledWork?
    private var state: PermissionGuideCardState?
    private var panel: (any PermissionGuidePanelDriving)?
    private var placement: PermissionGuideGeometry.Placement?
    private var cardSize = CGSize.zero
    private var lastFrame: CGRect?
    private var followedNumber: Int?
    private var isShowing = false
    private var hasAppeared = false

    /// Called the first time the card is on screen in a guide: the guide has really appeared.
    var onAppeared: @MainActor () -> Void = {}

    private(set) var isActive = false
    /// How the last guide ended; nil while one is up or before the first.
    private(set) var lastEnding: Ending?

    init(environment: Environment) {
        self.environment = environment
        model = PermissionGuideModel(version: environment.version)
    }

    /// Whether the card is on screen at this moment.
    var isCardVisible: Bool { isShowing }
    var step: PermissionGuideModel.Step { model.step }

    // MARK: Beginning and ending

    /// Starts the guide: it looks for the window of System Settings, and when it has it, shows
    /// the card beside it. Call it when System Settings is being opened.
    func begin() {
        if isActive {
            model.startOver()
            placement = nil
            syncCard()
            polling?.start()
            return
        }
        isActive = true
        lastEnding = nil
        model = PermissionGuideModel(version: environment.version)
        tracker = PermissionGuideTracker(startedAt: environment.clock())
        placement = nil
        lastFrame = nil
        followedNumber = nil
        isShowing = false
        hasAppeared = false
        let card = PermissionGuideText.card(
            for: model.step, version: environment.version, locale: environment.locale())
        cardSize = environment.measure(model.step, card)
        state = PermissionGuideCardState(
            step: model.step, card: card, appURL: environment.appURL, icon: environment.icon)

        let polling = PermissionPolling(
            scheduler: environment.scheduler, ask: environment.ask,
            onAllowed: { [weak self] in self?.permissionIsThere() })
        polling.start()
        self.polling = polling
        ordering = environment.scheduler.schedule(
            after: Self.orderingInterval, every: Self.orderingInterval
        ) { [weak self] in self?.putBackInFront() }
        environment.ticker.start { [weak self] in self?.frame() }
    }

    /// Stops the guide, and takes the card off the screen.
    func end() {
        finish(.stopped)
    }

    private func finish(_ ending: Ending) {
        guard isActive else { return }
        isActive = false
        lastEnding = ending
        environment.ticker.stop()
        polling?.stop()
        polling = nil
        ordering?.cancel()
        ordering = nil
        panel?.setMouseThrough(false)
        panel?.hide()
        panel = nil
        state = nil
        tracker = nil
        isShowing = false
        followedNumber = nil
    }

    // MARK: Following the window

    /// One frame of the display: asks the tracker what the window of System Settings is doing,
    /// and does what it says.
    private func frame() {
        guard isActive,
            let output = tracker?.tick(now: environment.clock(), source: environment.source)
        else { return }
        switch output {
        case .searching, .holding:
            break
        case .hide:
            hideCard()
        case .follow(let window):
            follow(window)
        case .close(let reason):
            finish(.tracker(reason))
        }
    }

    private func follow(_ window: SettingsWindow) {
        guard let state else { return }
        let windowFrame = PermissionGuideGeometry.screenFrame(
            fromWindowServer: window.frame, primaryHeight: environment.primaryHeight())
        guard
            let visible = PermissionGuideGeometry.visibleFrame(
                for: windowFrame, in: environment.displays())
        else { return }
        let result = PermissionGuideGeometry.place(
            size: cardSize, window: windowFrame, visible: visible, previous: placement)
        placement = result.placement
        let frame = PermissionGuideGeometry.panelFrame(
            forCard: result.frame, placement: result.placement)
        followedNumber = window.number
        if state.placement != result.placement { state.placement = result.placement }

        let panel = self.panel ?? environment.makePanel(state, actions)
        self.panel = panel
        if !isShowing {
            panel.present(at: frame, above: window.number)
            isShowing = true
            lastFrame = frame
            if !hasAppeared {
                hasAppeared = true
                environment.announce(state.card.title)
                onAppeared()
            }
        } else if frame != lastFrame {
            panel.move(to: frame)
            lastFrame = frame
        }
    }

    private func hideCard() {
        guard isShowing else { return }
        panel?.hide()
        isShowing = false
        lastFrame = nil
    }

    /// Puts the card back in front of the window of System Settings when something has been
    /// raised over it.
    private func putBackInFront() {
        guard isShowing, let panel, let number = followedNumber,
            !panel.isAbove(windowNumber: number)
        else { return }
        panel.orderAbove(windowNumber: number)
    }

    /// System Settings was activated: its window may have been raised over the card, so the card
    /// goes back at once and not at the next check.
    func settingsWasActivated() {
        putBackInFront()
    }

    // MARK: The state of the card

    private func syncCard() {
        guard let state else { return }
        let card = PermissionGuideText.card(
            for: model.step, version: environment.version, locale: environment.locale())
        cardSize = environment.measure(model.step, card)
        state.step = model.step
        state.card = card
    }

    /// A process of the app that has just started read the permission as there.
    private func permissionIsThere() {
        guard isActive else { return }
        model.permissionReading(granted: true)
        syncCard()
    }

    private lazy var actions = PermissionGuideActions(
        close: { [weak self] in self?.finish(.closed) },
        notListed: { [weak self] in
            self?.model.userFoundNothing()
            self?.syncCard()
        },
        alreadyOn: { [weak self] in
            guard let self else { return }
            model.userTurnedItOn()
            polling?.stop()
            syncCard()
        },
        reopen: { [weak self] in self?.environment.reopen() },
        dragBegan: { [weak self] in self?.panel?.setMouseThrough(true) },
        dragEnded: { [weak self] in self?.panel?.setMouseThrough(false) })
}

extension PermissionGuideController {
    /// The controller of the app: the real window server, display link, clock, displays and
    /// child process. SnapFlare is reopened with `--wait-for-lock`, so that the new process
    /// waits for this one to quit (F-018), and this one quits when macOS has opened it.
    static func live() -> PermissionGuideController {
        let controller = PermissionGuideController(
            environment: Environment(
                version: .current, source: SettingsWindowList(), ticker: DisplayLinkTicker(),
                scheduler: MainScheduler(), clock: { ProcessInfo.processInfo.systemUptime },
                displays: {
                    NSScreen.screens.map {
                        PermissionGuideGeometry.Display(
                            frame: $0.frame, visibleFrame: $0.visibleFrame)
                    }
                },
                primaryHeight: { CGDisplayBounds(CGMainDisplayID()).height },
                locale: { .current },
                measure: { step, card in PermissionGuideCardMetrics.size(step: step, card: card) },
                makePanel: { state, actions in
                    PermissionGuidePanel(state: state, actions: actions)
                },
                ask: { await PreflightChild.askForThisApp() },
                reopen: {
                    Relauncher.live.launch(
                        Bundle.main.bundleURL, [LaunchArguments.waitForLock]
                    ) { error in
                        if error == nil { NSApp.terminate(nil) }
                    }
                },
                announce: { line in
                    NSAccessibility.post(
                        element: NSApp as Any, notification: .announcementRequested,
                        userInfo: [
                            .announcement: line,
                            .priority: NSAccessibilityPriorityLevel.high.rawValue,
                        ])
                },
                appURL: Bundle.main.bundleURL,
                icon: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)))
        // The notification center keeps the observer for as long as the app runs, as the
        // controller does.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak controller] notification in
            let app =
                notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication
            guard app?.bundleIdentifier == SettingsWindowList.bundleIdentifier else { return }
            MainActor.assumeIsolated { controller?.settingsWasActivated() }
        }
        return controller
    }
}
