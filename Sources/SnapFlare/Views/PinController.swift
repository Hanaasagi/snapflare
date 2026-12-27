import AppKit
import os

/// Keeps the pins: the screenshots that stay on the screen (F-105).
///
/// A pin is a panel of its own with a `PinContentView` in it. `PinLifecycle` decides what has to
/// happen to each, `PinRoster` counts them, and the geometry is in `PinGeometry`; this class only
/// carries it out with windows and animations. Nothing of that is covered by unit tests, because
/// it needs a real screen; the L4 steps of F-105 check it.
@MainActor
final class PinController {
    /// A screenshot to pin, and what the pin needs to copy it and drag it out.
    struct Request {
        let shot: Shot
        /// The encoding the clipboard and the file use as well.
        let png: EncodedPNG
        /// When the screenshot was taken. The dragged file is named after that moment.
        let capturedAt: Date
        /// How the pin comes onto the screen: from the thumbnail or the tile it was made from, or
        /// in the place of the selection (M11.4, F-020).
        let arrival: PinGeometry.Arrival
        /// The display the screenshot was taken from. The pin appears there.
        let displayID: CGDirectDisplayID
        /// Called, on any thread, when a drag could not deliver the file.
        let onDragFailure: @Sendable (Error) -> Void
    }

    /// How the pins stay on screen while the user slides between desktops, and the only place
    /// that chooses it (ADR-014, ADR-022): their own Space at level 0, which lies under the menu
    /// bar and the menus of the system, and the window level `.floating`, which puts them above
    /// the windows of apps. If a pin drops out of sight around a desktop change, ADR-022 decision
    /// 6 moves them to the thumbnails' Space: `OverlaySpace.pinLevel` and the level here.
    static let defaultPinning: any ThumbnailPinning = OverlaySpacePinning(
        space: .pins, level: .floating)

    static let shared = PinController(pinning: defaultPinning)

    /// Releases what the pinning holds. Called when the app quits.
    static func tearDown() {
        defaultPinning.tearDown()
    }

    /// The pin slides from the thumbnail to its place and grows to its size in this time, starting
    /// and ending slowly.
    private static let handOffDuration: TimeInterval = 0.4
    /// An unpinned pin shrinks to this share of its size as it fades out, in this time.
    private static let closeShare: CGFloat = 0.96
    private static let closeDuration: TimeInterval = 0.15
    /// A pin comes back after a selection session in this time.
    private static let revealDuration: TimeInterval = 0.12

    @MainActor
    private struct Entry {
        let panel: NSPanel
        let view: PinContentView
        let picture: PinPicture
        /// Where the pin is going while its hand-off animation runs, nil otherwise. The window is
        /// on its way, so the next pin has to be laid out around where this one will be.
        var destination: CGRect?

        /// The frame the layout of the next pin has to leave free.
        var frameForLayout: CGRect { destination ?? panel.frame }
    }

    private var roster = PinRoster()
    private var entries: [PinRoster.ID: Entry] = [:]
    /// What the latest drag carries. The destination may ask for the file after the drag session
    /// is over, so something has to keep the promise alive until then, as for the thumbnail.
    private var retainedPromise: ScreenshotFilePromise?

    private let pinning: any ThumbnailPinning
    private let clipboard: ClipboardWriter
    /// Keeps the menu and tooltips of every pin in the app's language (F-009, ADR-057).
    private var languageBinding: LanguageBinding?
    private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "pin")

    private init(pinning: any ThumbnailPinning, clipboard: ClipboardWriter = ClipboardWriter()) {
        self.pinning = pinning
        self.clipboard = clipboard
        // The menu and the tooltips are asked again when the menu opens and the pointer
        // hovers, so giving each view the locale is enough; they are not cached strings. The
        // picture and its SwiftUI labels follow LanguageRoot.
        languageBinding = LanguageBinding { [weak self] locale in
            guard let entries = self?.entries.values else { return }
            for entry in entries { entry.view.locale = locale }
        }
        // The controller lives as long as the app, so this observer is never removed.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The queue is the main queue.
            MainActor.assumeIsolated { self?.broadcast(.displaysChanged) }
        }
    }

    /// How many pins there are, not counting the ones on their way out.
    var count: Int { roster.count }

    // MARK: - From outside

    /// Pins the screenshot of `request`. From a thumbnail it slides to the first free place in the
    /// top-right corner of the display; from a selection it appears where the selection was, as
    /// large as it was.
    func pin(_ request: Request) {
        let screens = NSScreen.screens
        guard
            let screen = screens.first(where: { $0.displayID == request.displayID })
                ?? screens.first
        else { return }

        let others = roster.ids.compactMap { id in
            roster.lifecycle(of: id)?.isCounted == true ? entries[id]?.frameForLayout : nil
        }
        let placement = PinGeometry.placement(
            for: request.arrival, imageSize: request.shot.pointSize, pins: others,
            visibleFrame: screen.visibleFrame)
        let frame = placement.frame
        let start = placement.start
        let animated = start != nil

        let id = roster.add()
        let picture = PinPicture(
            shot: request.shot, png: request.png, capturedAt: request.capturedAt,
            displaySize: frame.size, backingScale: screen.backingScaleFactor)
        let view = PinContentView(picture: picture) { [self] in
            makePromise(for: picture, onFailure: request.onDragFailure)
        }
        view.locale = LanguageStore.shared.snapshot.uiLocale
        let panel = PinPanel(
            contentRect: start ?? frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.contentView = view
        // The entry keeps the panel alive; closing must not release it again.
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = pinning.level
        panel.collectionBehavior = pinning.collectionBehavior
        connect(view, of: panel, id: id)
        entries[id] = Entry(
            panel: panel, view: view, picture: picture, destination: animated ? frame : nil)

        panel.orderFrontRegardless()
        // Moved once it is on screen, as the thumbnail is.
        pinning.pin(windowNumber: panel.windowNumber)
        if animated {
            animate(
                panel, to: frame, alpha: 1, duration: Self.handOffDuration,
                timing: .easeInEaseOut
            ) { [weak self] in
                self?.entries[id]?.destination = nil
                panel.invalidateShadow()
                view.refreshHover()
            }
        } else {
            view.refreshHover()
        }
        // A pin that appears where the selection was cannot be told from the picture under it:
        // its border breathes for a few seconds to say that it is there (F-020).
        if request.arrival.breathes { view.beginArrival() }
    }

    /// Takes every pin out of the way of a selection session, at once: not drawn and not hit.
    /// A pin that is being dragged out waits for the drag to end.
    func hideForSelection() {
        broadcast(.selectionBegan)
    }

    /// Brings the pins back after the selection session.
    func restoreAfterSelection() {
        broadcast(.selectionEnded)
    }

    /// Unpins every pin.
    func unpinAll() {
        broadcast(.unpinRequested)
    }

    // MARK: - Lifecycle

    private func handle(_ event: PinLifecycle.Event, id: PinRoster.ID) {
        perform(roster.send(event, to: id), on: id)
    }

    private func broadcast(_ event: PinLifecycle.Event) {
        for (id, effects) in roster.broadcast(event) {
            perform(effects, on: id)
        }
    }

    private func perform(_ effects: [PinLifecycle.Effect], on id: PinRoster.ID) {
        for effect in effects {
            perform(effect, on: id)
        }
    }

    private func perform(_ effect: PinLifecycle.Effect, on id: PinRoster.ID) {
        guard let entry = entries[id] else { return }
        switch effect {
        case .fadeSource(let isSource):
            entry.view.setDragSource(isSource)
        case .showDropBadge:
            entry.view.showDropBadge()
        case .hide:
            // At once and without animation, and out of the reach of the mouse.
            entry.panel.alphaValue = 0
            entry.panel.ignoresMouseEvents = true
        case .reveal:
            entry.panel.ignoresMouseEvents = false
            animate(
                entry.panel, to: entry.panel.frame, alpha: 1, duration: Self.revealDuration,
                timing: .easeOut
            ) {}
            // The pointer may be on the pin, and no enter event comes for a pin that was hidden.
            entry.view.refreshHover()
        case .relocate:
            relocate(entry)
        case .close:
            close(entry, id: id)
        }
    }

    // MARK: - Window

    /// Hooks the view up to the window and to the controller, for the pin `id`.
    private func connect(_ view: PinContentView, of panel: NSPanel, id: PinRoster.ID) {
        view.frameOnScreen = { [unowned panel] in panel.frame }
        view.setFrameOnScreen = { [unowned panel] frame in Self.set(frame, on: panel) }
        view.backingScale = { [unowned panel] in panel.backingScaleFactor }
        view.unpinAllCount = { [weak self] in self?.roster.count ?? 1 }
        view.onPress = { [unowned panel] in panel.orderFrontRegardless() }
        view.onUnpin = { [weak self] in self?.handle(.unpinRequested, id: id) }
        view.onUnpinAll = { [weak self] in self?.unpinAll() }
        view.onCopy = { [weak self] in self?.copy(id) }
        view.onDragBegan = { [weak self] in self?.handle(.dragOutBegan, id: id) }
        view.onDragEnded = { [weak self] accepted in
            self?.handle(.dragOutEnded(accepted: accepted), id: id)
        }
    }

    /// Sets the frame of the panel. A change of the size also makes the shadow be drawn again,
    /// which the window server would otherwise keep in the old shape.
    private static func set(_ frame: NSRect, on panel: NSPanel) {
        if panel.frame.size == frame.size {
            panel.setFrameOrigin(frame.origin)
        } else {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }

    private func relocate(_ entry: Entry) {
        let frame = entry.panel.frame
        let fitted = PinGeometry.fitted(frame, in: PinContentView.screenDisplays())
        guard fitted != frame else { return }
        Self.set(fitted, on: entry.panel)
        entry.picture.fit(displaySize: fitted.size, backingScale: entry.panel.backingScaleFactor)
    }

    /// Fades the pin out, a little smaller, and closes its window. Nothing can be grabbed from a
    /// pin on its way out.
    private func close(_ entry: Entry, id: PinRoster.ID) {
        entry.panel.ignoresMouseEvents = true
        let frame = entry.panel.frame
        let shrunk = frame.insetBy(
            dx: frame.width * (1 - Self.closeShare) / 2,
            dy: frame.height * (1 - Self.closeShare) / 2)
        animate(
            entry.panel, to: shrunk, alpha: 0, duration: Self.closeDuration, timing: .easeIn
        ) { [weak self] in
            self?.finishClosing(id)
        }
    }

    private func finishClosing(_ id: PinRoster.ID) {
        // Closing the window takes it out of the Space.
        entries[id]?.panel.close()
        entries[id] = nil
        _ = roster.send(.closeFinished, to: id)
        roster.remove(id)
    }

    private func animate(
        _ panel: NSPanel, to frame: CGRect, alpha: CGFloat, duration: TimeInterval,
        timing: CAMediaTimingFunctionName, completion: @escaping @MainActor () -> Void
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = alpha
        } completionHandler: {
            // AppKit calls this on the main thread.
            MainActor.assumeIsolated { completion() }
        }
    }

    // MARK: - Copy and drag

    /// Copy in the menu of a pin. A failure is logged and not shown: the clipboard is not
    /// something the user can fix, and the pin is not in the way of anything.
    private func copy(_ id: PinRoster.ID) {
        guard let picture = entries[id]?.picture else { return }
        do {
            try clipboard.write(
                png: picture.png, pixelCount: picture.pixelCount, tiff: picture.tiff)
        } catch {
            log.error("copying a pin failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func makePromise(
        for picture: PinPicture, onFailure: @escaping @Sendable (Error) -> Void
    ) -> NSFilePromiseProvider {
        let promise = ScreenshotFilePromise(
            png: picture.png, capturedAt: picture.capturedAt,
            template: String(localized: "file.screenshot.name", bundle: .snapflare),
            folder: .live, onFailure: onFailure)
        retainedPromise = promise
        return promise
    }
}

/// A panel that never takes the keyboard focus or the active state from the app in front.
private final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
