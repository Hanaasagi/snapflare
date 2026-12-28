import AppKit
import SwiftUI

/// What the controller of the layer of the attributes asks of the layer itself: how large it wants
/// to be, to be put somewhere, and to be taken away. The real one is a window
/// (`AttributeLayerPanel`); a test has one that only writes down what it was asked.
@MainActor
protocol AttributeLayerPresenting: AnyObject {
    /// The size the layer is for what the state says now: as wide as its row, and as high as the
    /// card and the caret.
    func fittingSize() -> CGSize
    /// Puts the layer in `placement`, on the screen, and brings it up if it was not there.
    func show(_ placement: AttributeLayerGeometry.Placement)
    /// Takes the layer off the screen.
    func hide()
}

/// What of the card changes with where it is: the edge the caret is on, and where it is.
@MainActor
final class AttributeLayerAppearance: ObservableObject {
    @Published var edge: AttributeLayerGeometry.Edge = .above
    @Published var caretX: CGFloat = 80
}

/// The card, with the appearance that the window gives it.
struct AttributeLayerContent: View {
    @ObservedObject var state: EditorState
    @ObservedObject var appearance: AttributeLayerAppearance
    @ObservedObject var auto: AutoMosaic
    var locale: Locale = .current

    var body: some View {
        Group {
            if case .smartMosaic = state.attributes {
                SmartMosaicCard(
                    auto: auto, state: state, edge: appearance.edge, caretX: appearance.caretX)
            } else {
                AttributeLayerCard(state: state, edge: appearance.edge, caretX: appearance.caretX)
            }
        }
        .environment(\.locale, locale)
    }
}

/// The hosting view of the card, which tells when the card wants another size: a tool with
/// other attributes is a card of another width.
private final class AttributeLayerHostingView: NSHostingView<AttributeLayerContent> {
    var onSizeChange: (() -> Void)?
    /// Called at the start of the layout pass, before super.layout() lays the new content out.
    var onBeforeLayout: (() -> Void)?

    override func layout() {
        onBeforeLayout?()
        super.layout()
    }

    override func invalidateIntrinsicContentSize() {
        // Not calling super: AppKit auto-sizing would grow the card about its old centre for a
        // frame when SwiftUI commits a new ideal size. The controller places it in the same turn.
        onSizeChange?()
    }

    /// A click on the card is on a control, and a control of a window that is not the key window
    /// takes the first click like any other.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The layer of the attributes as a window of its own (M10.4, ADR-041): a borderless panel that
/// is a child of the editor window, so that it is where the editor is and goes with it, and can
/// be above the bar, outside the editor window, where no view of the editor reaches.
///
/// It takes the keyboard only while the watermark's card is the one shown (M11.9, F-023): that
/// card has a text field. Every other card is buttons and sliders only, and the panel stays out
/// of the key path, so the editor window keeps the keyboard and a text that is being typed goes
/// on where it was (probe, macOS 26.6.2: the controls of a child panel that cannot become key are
/// clicked, the parent stays key, and its first responder is the same). The panel is not told where it is by the system: the
/// controller says (`AttributeLayerGeometry`), after every move and resize of the window, since
/// a child follows its parent's moves and not its size, and a frame that does not fit the screen
/// is moved by the system into it.
final class AttributeLayerPanel: NSPanel, AttributeLayerPresenting {
    /// What the card is told of where it is (the edge its caret is on, and where): read by the tests.
    let look: AttributeLayerAppearance
    private let host: AttributeLayerHostingView
    private weak var editor: NSWindow?
    private let state: EditorState
    private let auto: AutoMosaic
    private var placedAttributes: EditorAttributes?
    private var placedDetecting = false
    private var placedFailed = false
    private var placedContentRevision = -1

    /// Told the new ideal size, measured before the card's layout pass lays the new content out.
    var onCommittedSize: ((CGSize) -> Void)?

    /// Told when the card wants another size than the one it has.
    var onSizeChange: (() -> Void)? {
        didSet { host.onSizeChange = onSizeChange }
    }

    init(editor: NSWindow, state: EditorState, auto: AutoMosaic, locale: Locale = .current) {
        let look = AttributeLayerAppearance()
        self.look = look
        self.state = state
        self.auto = auto
        host = AttributeLayerHostingView(
            rootView: AttributeLayerContent(
                state: state, appearance: look, auto: auto, locale: locale))
        self.editor = editor
        // Not deferred: the system's number for the window is there from the start, which is what
        // a capture that keeps the layer goes by (`EditorWindow.windowIDs`).
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        // Not a window to be found by name among the windows of the app, only by VoiceOver.
        title = RecentsText.string("editor.layer.title", locale: locale)
        isMovable = false
        collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        // The window takes the size it is given; the card says what it needs (`fittingSize`).
        contentView = host
        host.onBeforeLayout = { [weak self] in self?.placeBeforeLayout() }
    }

    /// Place the new frame before the layout pass lays the new content out. The live card still
    /// holds the previous content until super.layout(), so a fresh hosting view reads the state as
    /// it is now and gives the new size; without this the new content is laid into the old frame.
    private func placeBeforeLayout() {
        let attrs = state.attributes
        let detecting = auto.isDetecting
        let failed = auto.didFail
        let revision = state.cardContentRevision
        guard
            attrs != placedAttributes || detecting != placedDetecting || failed != placedFailed
                || revision != placedContentRevision
        else { return }
        placedAttributes = attrs
        placedDetecting = detecting
        placedFailed = failed
        placedContentRevision = revision
        let sizer = NSHostingView(rootView: host.rootView)
        sizer.layoutSubtreeIfNeeded()
        let size = sizer.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        onCommittedSize?(size)
    }

    /// The watermark's card has a text field, so the panel takes the keyboard while that tool is
    /// on (M11.9, F-023). The other tools' cards are buttons and sliders only, and keep the
    /// editor window the key window, as before.
    override var canBecomeKey: Bool { state.attributes == .watermark }
    override var canBecomeMain: Bool { false }

    /// The editor's shortcuts, forwarded while this panel is the key window: the field editor
    /// takes the keys of typing, and the window's own shortcuts still work.
    var commands: (@MainActor () -> EditorCommands)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handle(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if handle(event) { return }
        super.keyDown(with: event)
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, let commands else { return false }
        return commands().handle(EditorKeyEvent(event))
    }

    /// Whole points, rounded up, so that the card is not cut at its edge and the layer is not put
    /// by a width that is half a point from the one it is made at.
    func fittingSize() -> CGSize {
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        return CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
    }

    func show(_ placement: AttributeLayerGeometry.Placement) {
        look.edge = placement.edge
        look.caretX = placement.caretX
        setFrame(placement.frame, display: false)
        // The card is drawn for where it is now before the shadow is worked out from it: the
        // shadow follows the outline, caret and all, which is on the other edge after a turn.
        host.layoutSubtreeIfNeeded()
        display()
        invalidateShadow()
        // A child window is ordered in with the window it is added to, so there is no `orderFront`
        // here; and `hide` took it off the window, which is what makes it a child again now.
        if parent == nil { editor?.addChildWindow(self, ordered: .above) }
        if state.attributes == .watermark { makeKey() }
    }

    func hide() {
        if isKeyWindow { editor?.makeKey() }
        editor?.removeChildWindow(self)
        orderOut(nil)
    }
}
