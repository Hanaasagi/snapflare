import AppKit
import OSLog
import UniformTypeIdentifiers

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "editor")

/// One editor window and everything that goes on in it, from the moment it opens until it closes
/// (F-005). It puts the pieces together and gives them the window to show their sheets on; what
/// each piece decides is in `EditorSession`, `EditorCommands` and `EditorGeometry`, which tests
/// cover. This class needs a real window and a real screen, so the L4 steps of F-005 cover it.
///
/// Whoever opened the window keeps the controller, and drops it when `onClose` is called.
@MainActor
final class EditorWindowController: NSObject, NSWindowDelegate {
    /// All three traffic lights, in the bar (M10.4); see `EditorWindowChrome`.
    static let styleMask = EditorWindowChrome.styleMask

    /// The window cannot go full screen, and cannot be maximized either (L4, 2026-12-13): the
    /// green light is grey, as it is in the windows of other editors of pictures. It was the full
    /// screen glyph from 2026-11-24 on, and a window that was maximized lost its bar. Only the
    /// full screen part of the behavior is set; where the window shows up among the desktops is
    /// left as it was.
    static let collectionBehavior: NSWindow.CollectionBehavior = [.fullScreenNone]

    private let window: EditorWindow
    private let session: EditorSession
    private let auto: AutoMosaic
    /// The QR codes of the picture of this window.
    private let qr: QRCodeScan
    /// The layer of the attributes above the bar, which goes when the window does.
    private let layer: AttributeLayerController
    private var onClose: (() -> Void)?
    /// Keeps the window title in the app's language (F-009, ADR-057).
    private var languageBinding: LanguageBinding?

    /// - Parameters:
    ///   - openCount: How many editor windows are open already, so that this one is not exactly on
    ///     top of them.
    ///   - exporter: Where the picture goes when the user copies or saves.
    ///   - onClose: Called once, when the window has closed.
    init(
        shot: Shot, openCount: Int, exporter: any EditorExporting, onClose: @escaping () -> Void
    ) {
        #if DEBUG
            let started = ContinuousClock.now
        #endif
        self.onClose = onClose

        // The window is made first, as small as it can be, to ask the system how high its bar is
        // and where the traffic lights end; with those the size it opens at is worked out.
        let window = EditorWindow(
            contentRect: CGRect(origin: .zero, size: EditorGeometry.minimumContentSize),
            styleMask: Self.styleMask, backing: .buffered, defer: false)
        EditorWindowChrome.configure(window)
        let chrome = EditorWindowChrome.measure(window)
        let visible = Self.visibleFrameUnderTheMouse()
        let contentSize = EditorGeometry.contentSize(
            forImage: shot.pointSize, in: visible, chrome: chrome)
        let frame = EditorGeometry.cascaded(
            EditorGeometry.windowFrame(contentSize: contentSize, in: visible),
            step: openCount, in: visible)
        // The wallpaper of the decoration (M10.3) is the one of the screen the window is on when
        // it is asked for, which is when the panel opens. The tool styles and the style of the
        // decoration are what the app remembered, read now and written when they change. Every
        // window has the same memory, so that the picture that the user chose for the background
        // in one is in the windows that open after it, until the app quits.
        let wallpaperSource: WallpaperSource = { [weak window] in
            await WallpaperCapture.live().capture(window?.screen?.displayID)
        }
        let state = EditorState(
            imageSize: shot.pointSize,
            viewport: CGSize(
                width: contentSize.width, height: contentSize.height - chrome.barHeight),
            pixelScale: shot.scale, memory: EditorStyleMemory.shared,
            wallpaperSource: wallpaperSource, scrollerWidth: Self.scrollerWidth)
        // The automatic mosaic of this window (F-103): it detects when the user asks, in the
        // window's own picture, and its result goes on the picture through the state.
        let image = shot.image
        let scale = shot.scale
        let auto = AutoMosaic(
            state: state,
            detect: { try await SensitiveDetector.live.detect(in: image, scale: scale) },
            memory: EditorStyleMemory.shared)
        self.auto = auto
        // The QR codes of this window (F-019): they are looked for once, in the picture of the
        // window as it opens, off the main thread; the button of the tool is there when they are
        // found.
        let qr = QRCodeScan.live(image: image, scale: scale)
        self.qr = qr
        // A session needs the window for its sheets, and the window needs the session for its
        // shortcuts and its close button. The hooks look the window up when they are called.
        self.window = window
        let session = EditorSession(
            shot: shot, state: state, exporter: exporter,
            hooks: EditorSession.Hooks(
                closeWindow: { [weak window] in window?.close() },
                performClose: { [weak window] in window?.performClose(nil) },
                showAlert: { _ = $0.run() },
                chooseFile: { [weak window] name, folder, completion in
                    guard let window else { return completion(nil) }
                    Self.chooseFile(name: name, folder: folder, on: window, completion: completion)
                },
                confirmDiscard: { [weak window] completion in
                    guard let window else { return completion(false) }
                    EditorCloseAlert.present(on: window, completion: completion)
                },
                hasSheet: { [weak window] in window?.attachedSheet != nil },
                isComposing: { [weak window] in
                    (window?.firstResponder as? NSTextView)?.hasMarkedText() ?? false
                },
                isTypingInField: { [weak window] in window?.hasFieldEditorFocus ?? false }),
            auto: auto)
        self.session = session
        let content = EditorContentView(
            shot: shot, state: state, auto: auto, qr: qr, chrome: chrome,
            locale: LanguageStore.shared.snapshot.uiLocale,
            onSave: { session.save() }, onCopy: { session.copy() })
        // The attributes are in a window of their own above the bar, which is told when the card
        // wants another size and when the window or the state change.
        let panel = AttributeLayerPanel(
            editor: window, state: state, auto: auto,
            locale: LanguageStore.shared.snapshot.uiLocale)
        let layer = AttributeLayerController(
            window: window, state: state, anchors: content, presenter: panel, auto: auto)
        panel.commands = { [weak panel, weak session] in
            var commands =
                session?.commands
                ?? EditorCommands(state: state, hasSheet: { false }, copy: {}, save: {}, close: {})
            commands.isTypingInField = {
                (panel?.firstResponder as? NSTextView)?.isFieldEditor ?? false
            }
            commands.isComposing = {
                (panel?.firstResponder as? NSTextView)?.hasMarkedText() ?? false
            }
            return commands
        }
        panel.onSizeChange = { [weak layer] in layer?.refresh() }
        panel.onCommittedSize = { [weak layer] size in layer?.noteCommittedSize(size) }
        self.layer = layer
        super.init()

        languageBinding = LanguageBinding { [weak window] locale in
            window?.title = RecentsText.string("editor.window.title", locale: locale)
        }
        window.contentMinSize = EditorGeometry.minimumContent(for: chrome)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = Self.collectionBehavior
        window.contentView = content
        window.commands = { [session] in session.commands }
        window.smartCard = { [weak self] in self?.auto }
        window.delegate = self
        window.setFrame(frame, display: false)
        window.makeKeyAndOrderFront(nil)
        layer.refresh()
        qr.start()
        #if DEBUG
            log.info(
                """
                editor window shown: \(shot.image.width) × \(shot.image.height) px in \
                \((ContinuousClock.now - started).milliseconds, format: .fixed(precision: 1)) ms
                """)
        #endif
    }

    // MARK: Display

    /// How much of the width of the canvas a scroller takes at its side: the width of one that has
    /// a column of its own, which is what the system gives with a mouse, and nothing for one that
    /// floats over the canvas, which is what it gives with a trackpad. A picture that is longer
    /// than the window has a scroller, and opens as large as the rest of the width allows.
    static var scrollerWidth: CGFloat {
        NSScroller.preferredScrollerStyle == .legacy
            ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }

    /// The usable area of the display under the mouse: not the display the screenshot was taken
    /// on, which may be gone.
    private static func visibleFrameUnderTheMouse() -> CGRect {
        let displays = NSScreen.displayInfos
        if let display = CaptureGeometry.display(containing: NSEvent.mouseLocation, in: displays),
            let screen = NSScreen.screens.first(where: { $0.displayID == display.id })
        {
            return screen.visibleFrame
        }
        return NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
    }

    // MARK: Save panel

    /// Asks where to save, as a sheet on `window`. Only PNG files, since that is what is written.
    private static func chooseFile(
        name: String, folder: URL, on window: NSWindow, completion: @escaping (URL?) -> Void
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = name
        panel.directoryURL = folder
        panel.canCreateDirectories = true
        panel.beginSheetModal(for: window) { response in
            completion(response == .OK ? panel.url : nil)
        }
    }

    // MARK: NSWindowDelegate

    /// The window is not zoomed to the size of the screen: the light for it is grey, and a call
    /// that does not go through the light says no here as well.
    func windowShouldZoom(_ window: NSWindow, toFrame newFrame: NSRect) -> Bool {
        false
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        session.windowShouldClose()
    }

    func windowWillClose(_ notification: Notification) {
        // The detections of this window are over, and so is the layer above its bar.
        auto.cancel()
        qr.cancel()
        layer.close()
        window.delegate = nil
        window.commands = nil
        window.smartCard = nil
        // Once: the window can only close once, but the launcher must not be told twice.
        let onClose = onClose
        self.onClose = nil
        onClose?()
    }
}

extension Duration {
    fileprivate var milliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
