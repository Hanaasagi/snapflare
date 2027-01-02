import Combine
import CoreGraphics
import Foundation

/// What the layer of the attributes shows (M10.4), above the bar and out of the editor window.
enum EditorAttributes: Equatable, Sendable {
    /// Nothing to set: the select tool with nothing selected, and the crop tool. The layer is not
    /// there, and there is no card of words in its place: what a tool is for is told by what it
    /// does under the pointer, its cursor and its handles, and not by a line of advice.
    case nothing
    /// The look of what is selected, or of what the tool draws next, or of the text that is being
    /// typed. What of the style there is to set depends on the kind: `AnnotationKind.usesColor`,
    /// `usesWidth`, `usesHighlightWidth`, `usesTextSize`, `canFill`, `hasBackground`,
    /// `usesEffect` and `usesDim`.
    case controls(kind: AnnotationKind, style: AnnotationStyle)
    /// The smart mosaic card (M11.7 supplement): a card target of its own, not a drawing tool.
    /// It takes the place of the tool's card while it is open, and gives it back when it closes.
    case smartMosaic
    /// The card of the one global watermark (M11.9, F-023): the words, the opacity and the color.
    case watermark
}

/// Everything that changes while an image is edited (F-005): the annotations, the crop, the tool,
/// the selection, the history, the zoom. The canvas, the bar and the layer of the attributes
/// only show it and report what the user did; the rules are here, where they can be tested
/// without a window.
///
/// Coordinates are image points (see `Annotation`), whatever the crop is: a crop does not move
/// the annotations, it only chooses which part of the screenshot is the picture.
@MainActor
final class EditorState: ObservableObject {
    /// How near the mouse has to be, in points of the screen, to hit an annotation. In points of
    /// the image it is less when zoomed in and more when zoomed out, so it feels the same.
    static let hitReach: CGFloat = 6

    /// The size of the whole screenshot, in points.
    let imageSize: CGSize
    /// Pixels to a point of the screenshot: 2 on a Retina display. A crop goes to whole pixels.
    let pixelScale: CGFloat

    /// The tool the next drag uses: the one that the user chose last, in this window or in an
    /// earlier one (`EditorStyleMemory`), and the arrow for a window that has no memory or a user
    /// who never chose one.
    @Published private(set) var tool: EditorTool = .arrow {
        didSet {
            // Another tool brings its own layer of attributes out, whether or not the one of the
            // tool before it was put away.
            if tool != oldValue { isAttributeLayerFolded = false }
        }
    }
    /// Whether the user put the layer of the attributes away, by clicking the tool that is on
    /// (`pressTool`). It does not outlive the tool, nor the window.
    @Published private(set) var isAttributeLayerFolded = false
    /// The annotations from the bottom to the top.
    @Published private(set) var annotations: [Annotation] = []
    /// What the drag in progress would make, drawn while the mouse is still down. While a text is
    /// typed it is the box behind its words, which the text view in the canvas does not draw.
    ///
    /// It changes with every move of the mouse, and only the canvas shows it, so it does not wake
    /// everything that looks at the state, the bar and the layer among them: the canvas hears of
    /// it from `draftChanges`, with what it was and what it is.
    private(set) var draft: Annotation? {
        didSet {
            if oldValue != nil || draft != nil {
                draftChanges.send(DraftChange(before: oldValue, after: draft))
            }
        }
    }

    /// The draft going from one thing to another, nil for none. Sent after it has.
    struct DraftChange: Equatable {
        let before: Annotation?
        let after: Annotation?
    }

    let draftChanges = PassthroughSubject<DraftChange, Never>()

    /// The text that is being typed (M3.2b), and where it goes when it is done.
    ///
    /// While it is typed it is not among `annotations`: the text view of the canvas draws its
    /// words and `draft` the box behind them. A text that is edited again leaves the list for as
    /// long as that takes, and goes back to its place.
    struct TextEditing: Equatable {
        /// The words, the look, and the box that fits them. Its top left corner is where it was
        /// begun, whatever the words are.
        var annotation: Annotation
        /// Where in `before` the text was, for one that is edited again; nil for a new one.
        fileprivate let index: Int?
        /// The annotations as they were when the typing began, for the history.
        fileprivate let before: [Annotation]
    }

    /// The text being typed, or nil. It changes with every key and only the canvas shows it, so,
    /// like `draft`, it does not wake the bar and the layer: the canvas hears of it from
    /// `textEditingChanges`, after it has.
    private(set) var textEditing: TextEditing? {
        didSet { textEditingChanges.send() }
    }

    let textEditingChanges = PassthroughSubject<Void, Never>()

    /// The part of the screenshot that is kept (M10.2), in image points, or nil for the whole of
    /// it. The annotations keep the places they have on the screenshot: what is outside the crop
    /// is not exported, but is visible again while adjusting the crop.
    @Published private(set) var crop: CGRect?

    /// The one global text watermark of this picture (M11.9, F-023). It is not an annotation: it
    /// is drawn over them, is not hit, and is not moved or resized. Only the text decides whether
    /// there is one; the color and the opacity alone do not make a watermark.
    @Published private(set) var watermark: WatermarkSettings = .standard
    /// Whether the remembered watermark has been applied to this picture once. Reopening the card
    /// does not apply it again, even after an undo took it off.
    private var watermarkHistoryApplied = false
    /// The watermark as it was when the words began to be typed, for one step of the history and
    /// one write of the memory when the typing ends.
    private var watermarkTextStart: WatermarkSettings?

    /// The rectangle that is being chosen with the crop tool, or nil. It is not a step of the
    /// history. Entering the tool, undo and redo restore the committed rectangle. Only the
    /// canvas and crop buttons follow the draft, via `cropSelectionChanges` on each move.
    private(set) var cropSelection: CGRect? {
        didSet {
            if oldValue != cropSelection {
                cropSelectionChanges.send(
                    CropSelectionChange(before: oldValue, after: cropSelection))
            }
        }
    }

    /// The selection of the crop going from one thing to another, nil for none. Sent after it has.
    struct CropSelectionChange: Equatable {
        let before: CGRect?
        let after: CGRect?
    }

    let cropSelectionChanges = PassthroughSubject<CropSelectionChange, Never>()

    /// The frame going from one rectangle to another: a crop, or an undo or a redo of one, the
    /// decoration coming or going, its margin changing, the crop tool beginning or ending (M10.3).
    /// Sent after it has, and not when the frame is the same.
    struct PictureChange: Equatable {
        let before: CGRect
        let after: CGRect
    }

    let pictureChanges = PassthroughSubject<PictureChange, Never>()

    @Published private(set) var selection: Annotation.ID? {
        didSet {
            // The handle that the mouse is on is a handle of what is selected. When the selection
            // changes with no mouse to say so, by Esc, a delete, an undo or a paste, the handle
            // is not under the mouse of anything any more.
            if oldValue != selection { setActiveHandle(nil, pressed: false) }
        }
    }
    @Published private(set) var zoom: EditorZoom
    /// True from the start of Copy or Save until it is over: nothing can be changed meanwhile.
    @Published private(set) var isBusy = false
    /// What the next annotation of each kind looks like. What the user changes is remembered for
    /// the next window, and the next launch (M10.3).
    @Published private var toolStyles: [AnnotationKind: AnnotationStyle] {
        didSet { rememberToolStyles(changedFrom: oldValue) }
    }

    /// Whether the picture is decorated: the background, the margin, the corners and the shadow
    /// of `decorationStyle` are on it, on the canvas and in what Copy and Save make (M10.3). It
    /// is not remembered: a window starts with it off.
    @Published private(set) var isDecorated = false
    /// Whether the panel of the decoration is out over the right edge of the canvas: the pointer
    /// pulled it out, or the user keeps it there. The decoration is on or off by the switch in
    /// the panel, whatever the panel does.
    @Published private(set) var isDecorationPanelOpen = false
    /// How the picture is decorated when it is. It is remembered for the next window, and the
    /// next launch, and it is not a step of the history.
    @Published private(set) var decorationStyle: DecorationStyle {
        didSet {
            if decorationStyle != oldValue { memory?.setDecoration(decorationStyle) }
        }
    }
    /// The picture of the wallpaper, when the panel got it. It lives in this window only.
    @Published private(set) var wallpaper: WallpaperState
    /// The picture that the user chose from a file for the background; nil until one is chosen.
    /// It is kept in memory by `memory` for the windows that open next, and never written to the
    /// disk (third round of M10.3).
    @Published private(set) var customImage: CGImage?
    /// What became of the file that was chosen last: being read, or not a picture.
    @Published private(set) var customImageStatus: CustomImageStatus
    /// How a file is read.
    private let customImageLoad: CustomImageLoad
    /// Which request for a picture is the last: an answer to an earlier one is of no use.
    private var customImageRequest = 0
    /// Where the wallpaper comes from; nil for none, which a Preview and most tests do.
    private let wallpaperSource: WallpaperSource?
    /// Which request for the wallpaper is the last: an answer to an earlier one is of no use.
    private var wallpaperRequest = 0
    /// When the wallpaper was asked for last, so that the panel does not ask again at once each
    /// time it comes out.
    private var wallpaperAskedAt: Date?
    /// The time, which a test sets by hand.
    private let now: () -> Date
    /// Where the styles are remembered; nil to remember nothing.
    private let memory: EditorStyleMemory?
    @Published private var undoStack: [Snapshot] = []
    @Published private var redoStack: [Snapshot] = []

    /// The smart mosaic choices of this session (M11.7 supplement). They are part of the history:
    /// undo restores the lever, the custom combination and the exclusions with the picture.
    @Published private(set) var smartSettings = SmartMosaicSettings() {
        didSet { cardContentRevision += 1 }
    }
    /// What the last detection of this picture found. Not part of the history: a result is of the
    /// picture, not a choice of the user.
    @Published private(set) var smartTargets: [SmartTarget] = [] {
        didSet { cardContentRevision += 1 }
    }
    /// Bumped whenever the smart card's content changes (lever, combination, exclusions, targets),
    /// so the layer places the new frame before the card lays its new content out. Distinct from
    /// `smartRevision`, which only invalidates a detection under way when history moves.
    private(set) var cardContentRevision = 0
    /// Bumped when history moves, so a detection that was under way cannot put its result on a
    /// picture the user has already undone or redone.
    private(set) var smartRevision = 0
    /// The state before a lever drag, for one step on release and a restore on Esc.
    private var smartLeverBefore: (annotations: [Annotation], settings: SmartMosaicSettings)?

    /// What a step of the history keeps: the annotations, and the crop they were seen through.
    private struct Snapshot: Equatable {
        let annotations: [Annotation]
        let crop: CGRect?
        let smart: SmartMosaicSettings
        let watermark: WatermarkSettings
    }

    /// The scroll view owns the scroll position. It saves it before the canvas expands and
    /// restores it after the previous zoom and frame are back on cancellation.
    enum CropViewportChange {
        case remember, restore, discard
        case reveal(CGRect)
    }
    let cropViewportChanges = PassthroughSubject<CropViewportChange, Never>()
    private var cropZoom: (before: EditorZoom, opening: EditorZoom)?
    private let scrollerWidth: CGFloat
    private var viewport: CGSize
    private var nextID: Annotation.ID = 1
    /// What ⌘C kept, for ⌘V. It belongs to this window and ends with it.
    private var copied: Copied?
    private var drag: Drag?

    var isPointingCallout: Bool {
        if case .pointing = drag { return true }
        return false
    }

    /// Whether the mouse is bending the selected arrow by its middle handle (M11.11). The quick
    /// edit lets this one drag go outside the selection: the depth of the arc is not the region's
    /// to decide (L4, 2026-12-29). Every other drag is kept inside as it always was.
    var isBending: Bool {
        if case .resizing(_, .bend, _)? = drag { return true }
        return false
    }
    /// A drag of a slider of the attribute card, from the press to the release (M10.8): see
    /// `beginAdjusting()`.
    private var adjusting: Adjusting?
    /// The handle of what is selected, or of what the crop tool chose, that the mouse is on or
    /// presses (M10.7): the canvas draws it larger. It changes with the mouse and only the canvas
    /// shows it, so, like `draft`, it does not wake the bar: the canvas hears of it from
    /// `activeHandleChanges`.
    private(set) var activeHandle: AnnotationHandle?
    /// Whether `activeHandle` is pressed: a drag that began on it is going on.
    private(set) var isPressingHandle = false
    let activeHandleChanges = PassthroughSubject<Void, Never>()
    /// The annotation that the arrow keys moved last, and when: another press of an arrow key
    /// soon after is one step of the history with the first.
    private var nudging: (id: Annotation.ID, at: Date)?
    /// How long after one press of an arrow key another one still belongs to the same step of the
    /// history, in seconds.
    static let nudgeMergeInterval: TimeInterval = 1
    /// The tool that was on when the crop tool was chosen: the one that is back when the crop
    /// ends, with ✓ or with ✕.
    private var toolBeforeCrop: EditorTool = .select
    /// The selection of the crop when the drag began, which Esc puts back.
    private var selectionBeforeDrag: CGRect?
    /// The annotations when the drag began: the history gets them if the drag changed anything,
    /// and Esc puts them back.
    private var beforeDrag: [Annotation] = []
    /// What waits for the state to be idle: see `whenIdle(_:)`.
    private var waiting: [@MainActor () -> Void] = []
    private var isSettling = false

    /// What a drag of a slider needs to know to be one step of the history and one write of what
    /// is remembered.
    private struct Adjusting {
        /// The annotations, and the steps that could be redone, as they were at the press: if the
        /// drag ends where it began, it leaves the history as it was.
        let annotations: [Annotation]
        let redoStack: [Snapshot]
        /// How each tool drew at the press: what is written to the memory at the release is what
        /// differs from it.
        let toolStyles: [AnnotationKind: AnnotationStyle]
        /// The watermark as it was at the press, for the opacity slider's one step.
        let watermark: WatermarkSettings
        /// Whether the drag has made its step of the history: at its first change.
        var hasStep = false
    }

    private enum Drag {
        case drawing(kind: AnnotationKind, start: CGPoint, style: AnnotationStyle)
        /// A step marker (M12.3): the press put a draft down at `start`; a drag pulls the arrow's
        /// tip out of it. The digit is fixed when the press begins, so a drag cannot change it.
        case stamping(number: Int, start: CGPoint, style: AnnotationStyle)
        /// A pen or a mosaic: the points of the stroke so far.
        case stroking(kind: AnnotationKind, style: AnnotationStyle, points: [CGPoint])
        case moving(original: Annotation, from: CGPoint)
        /// A handle or an edge of the selected annotation, with how far the part of the annotation
        /// that it moves is from the press: the part follows the mouse at that distance, so that it
        /// does not jump to it when the drag begins (the handles stand outside the shape).
        case resizing(original: Annotation, handle: AnnotationHandle, grab: CGSize)
        /// The handle of a text, which gives its words another size.
        case sizing(original: Annotation, grab: CGSize)
        case pointing(original: Annotation, from: CGPoint)
        /// The crop tool: a new selection, with one corner where the press was.
        case choosing(start: CGPoint)
        /// The crop tool: the selection is taken by its inside and carried.
        case carrying(original: CGRect, from: CGPoint)
        /// The crop tool: the selection is taken by a handle and changed; `grab` is as for
        /// `resizing`.
        case reshaping(original: CGRect, handle: AnnotationHandle, grab: CGSize)
    }

    /// - Parameter viewport: The room for the canvas in the window, which the zoom that fits the
    ///   whole image is worked out from.
    /// - Parameter pixelScale: Pixels to a point of the screenshot, which a crop is made to.
    /// - Parameter memory: Where how the tools draw and how the picture is decorated are
    ///   remembered between windows (M10.3). They are read from it now and written to it when
    ///   they change. With none, a window starts with the factory styles and keeps what it
    ///   changes to itself.
    /// - Parameter wallpaper: What the window knows of the wallpaper to begin with.
    /// - Parameter wallpaperSource: How the wallpaper is got when the panel of the decoration
    ///   comes out. With none there is no wallpaper.
    /// - Parameter now: What time it is, for how long ago the wallpaper was asked for.
    /// - Parameter customImage: The picture of the user's own that the window begins with. With
    ///   none, it is the one that `memory` has kept, if it has: a window that opens while the app
    ///   runs has the picture that an earlier window was given, and the first one after a launch
    ///   has none.
    /// - Parameter customImageStatus: What the window knows of the last file that was chosen to
    ///   begin with: nothing, in a window that is opened.
    /// - Parameter customImageLoad: How the file that the user chose is read.
    /// - Parameter scrollerWidth: The width of the scroller that takes a column of its own at the
    ///   side of the canvas, which a picture that is longer than the window needs: the zoom that
    ///   a long picture opens with is made for what is left of the width (`EditorZoom.opening`).
    ///   None for the scrollers that float over the canvas, which is what the system has with a
    ///   trackpad.
    init(
        imageSize: CGSize, viewport: CGSize = .zero, pixelScale: CGFloat = 1,
        memory: EditorStyleMemory? = nil, wallpaper: WallpaperState = .notAsked,
        wallpaperSource: WallpaperSource? = nil, now: @escaping () -> Date = Date.init,
        customImage: CGImage? = nil, customImageStatus: CustomImageStatus = .idle,
        customImageLoad: @escaping CustomImageLoad = CustomImageLoader.live,
        scrollerWidth: CGFloat = 0
    ) {
        self.imageSize = imageSize
        self.viewport = viewport
        self.scrollerWidth = scrollerWidth
        self.pixelScale = pixelScale
        self.memory = memory
        self.wallpaper = wallpaper
        self.wallpaperSource = wallpaperSource
        self.now = now
        let picture = customImage ?? memory?.customImage
        self.customImage = picture
        self.customImageStatus = customImageStatus
        self.customImageLoad = customImageLoad
        zoom = .opening(imageSize: imageSize, viewport: viewport, scrollerWidth: scrollerWidth)
        if let remembered = memory?.lastTool() { tool = remembered }
        toolStyles =
            memory?.toolStyles()
            ?? Dictionary(
                uniqueKeysWithValues: AnnotationKind.allCases.map { ($0, $0.standardStyle) })
        var style = memory?.decoration() ?? DecorationStyle()
        // The picture is not remembered between launches, and the choice of it is: a window that
        // has the choice and no picture to draw has the background that is chosen at first.
        if style.background == .customImage && picture == nil {
            style.background = DecorationStyle.standard.background
        }
        decorationStyle = style
    }

    /// Writes the style of each tool that is not what it was. Only those: a window that changed
    /// one tool does not write over what another window changed in a second one.
    ///
    /// While a slider is dragged nothing is written: the styles pass through every percent on the
    /// way, and the release writes the one that it ended on (`endAdjusting()`).
    private func rememberToolStyles(changedFrom old: [AnnotationKind: AnnotationStyle]) {
        guard let memory, adjusting == nil else { return }
        for kind in EditorStyleMemory.kinds {
            guard let style = toolStyles[kind], style != old[kind] else { continue }
            memory.setStyle(style, for: kind)
        }
    }

    /// The whole screenshot.
    private var imageBounds: CGRect { CGRect(origin: .zero, size: imageSize) }

    /// The committed picture, including while a replacement crop is pending. Pasting,
    /// annotation bounds, output size and export must not follow the expanded canvas.
    var picture: CGRect { crop ?? imageBounds }

    /// Quick edit clips a full-size picture without applying a crop to the editor.
    var quickEditRegion: CGRect?
    var calloutBounds: CGRect { quickEditRegion ?? picture }

    /// During typing the only control on the canvas is the callout tip.
    var chromeAnnotation: Annotation? {
        if let draft, draft.kind == .text, draft.style.textBackground == .callout,
            draft.callout != nil
        {
            return draft
        }
        return selectedAnnotation
    }

    /// Only the crop tool can see and reach beyond the committed picture.
    var canvasPicture: CGRect { tool == .crop ? imageBounds : picture }

    // MARK: Decoration

    /// The decoration the canvas shows round the picture; nil when the picture is not decorated,
    /// and while the crop tool is on, which shows the picture as it is: what is chosen in it is
    /// chosen in the picture and not in the decoration (M10.3).
    var shownDecoration: Decoration? {
        guard isDecorated, tool != .crop else { return nil }
        return Decoration(
            style: decorationStyle, wallpaper: wallpaper.image, customImage: customImage)
    }

    /// The decoration of the picture in numbers: the margin that is drawn, the size of the
    /// whole, the corners, the shadow. It is what the canvas and the export both draw by.
    var decorationLayout: DecorationLayout {
        let pixels = CropGeometry.pixels(of: picture, scale: pixelScale)
        return DecorationLayout(
            style: decorationStyle, pictureWidth: Int(pixels.width),
            pictureHeight: Int(pixels.height), scale: pixelScale)
    }

    /// What the canvas is the size of, and what the zoom fits: the picture, and the margin of
    /// the decoration round it when that is shown. The points of the annotations and of the
    /// mouse go to the points of the canvas by where the corner of it is (`EditorCanvasGeometry`).
    var frame: CGRect {
        guard shownDecoration != nil else { return canvasPicture }
        return decorationLayout.frame(around: picture)
    }

    /// What Copy and Save put round the picture: the decoration when it is on, whatever tool is
    /// in use.
    var exportDecoration: Decoration? {
        isDecorated
            ? Decoration(
                style: decorationStyle, wallpaper: wallpaper.image, customImage: customImage)
            : nil
    }

    /// The size, in pixels, of the picture that Copy and Save make.
    var outputPixelSize: CGSize {
        if isDecorated { return decorationLayout.frameSize }
        let pixels = CropGeometry.pixels(of: picture, scale: pixelScale)
        return CGSize(width: pixels.width, height: pixels.height)
    }

    /// Whether the panel of the decoration may come out now. It does not with the crop tool on,
    /// where the decoration is not shown and the handle is not there, nor while Copy or Save is
    /// going on, nor while the mouse is dragging something.
    var canShowDecorationPanel: Bool { !isBusy && drag == nil && tool != .crop }

    /// How long after asking for the wallpaper the panel does not ask for it again when it comes
    /// out: it comes and goes as the pointer does, and a wallpaper does not change that often.
    static let wallpaperRefreshInterval: TimeInterval = 5

    /// Brings the panel in or puts it away, which is all that a click on its handle and the
    /// pointer leaving it do: the decoration is as it was. Putting it away always works.
    /// Bringing it in does not when `canShowDecorationPanel` says no, and asks for the wallpaper
    /// again, so that it is the one of now, unless that was done a few seconds ago.
    func setDecorationPanel(open: Bool) {
        guard open else {
            isDecorationPanelOpen = false
            return
        }
        guard canShowDecorationPanel, !isDecorationPanelOpen else { return }
        isDecorationPanelOpen = true
        if let asked = wallpaperAskedAt,
            now().timeIntervalSince(asked) < Self.wallpaperRefreshInterval
        {
            return
        }
        refreshWallpaper()
    }

    /// The switch of the panel: the decoration on or off. The panel stays as it is. A text that
    /// is being typed ends first, as it does for what else changes the picture.
    func setDecorated(_ decorated: Bool) {
        guard !isBusy, drag == nil, decorated != isDecorated else { return }
        endTextEditing()
        reframing { isDecorated = decorated }
    }

    /// What is behind the picture. Chosen in the panel, remembered, and not a step of the
    /// history. A choice ends the note of a file that could not be read: the user has moved on.
    /// A color of the user's own is also the one that a swatch of the custom color would bring
    /// back (the panel has none now).
    func setDecorationBackground(_ background: DecorationBackground) {
        guard !isBusy else { return }
        endNoteOfUnreadableFile()
        decorationStyle.background = background
    }

    /// The user has moved on from a file that could not be read: the note of it ends.
    private func endNoteOfUnreadableFile() {
        if customImageStatus == .failed { customImageStatus = .idle }
    }

    /// A press on the sixteenth swatch of the panel, the one of the picture of the user's own. A
    /// picture that the user chose before becomes the background when it is not, and the answer
    /// is false. When it already is, or there is none yet, nothing changes and the answer is
    /// true: the user is to be asked for a picture. While the file that was chosen last is being
    /// read, or while Copy or Save is going on, the swatch takes no press: nothing changes and
    /// the answer is false. A press ends the note of a file that could not be read: the user has
    /// moved on.
    func pressCustomBackground() -> Bool {
        guard !isBusy, customImageStatus != .loading else { return false }
        endNoteOfUnreadableFile()
        guard customImage != nil, decorationStyle.background != .customImage else { return true }
        decorationStyle.background = .customImage
        return false
    }

    // PARKED (custom color entry): the press on the swatch when it was the one of a color of the
    // user's own, which asked for a color at the color panel. The swatch asks for a picture now,
    // above; the color may come back as a feature of its own. The data side of it stays in use:
    // `DecorationBackground.custom`, `DecorationStyle.customColor`, the key that stores it and
    // the drawing of it. To bring the entry back, give it a place in the panel and uncomment
    // this, `DecorationPanel.pickCustomColor` and what `EditorContentView` does with the picker.
    //
    // /// A press on the swatch of the custom color. A color that the user chose before becomes
    // /// the background when it is not, and the answer is false. When it already is, or there is
    // /// none yet, nothing changes and the answer is true: the user is to be asked for a color.
    // func pressCustomColorBackground() -> Bool {
    //     guard !isBusy else { return false }
    //     guard let color = decorationStyle.customColor,
    //         decorationStyle.background != .custom(color)
    //     else { return true }
    //     decorationStyle.background = .custom(color)
    //     return false
    // }

    /// The folder that the panel which asks for a picture starts in: the one that the last
    /// picture was chosen from, in this launch or an earlier one; nil when there was none, and
    /// for a window with no memory.
    var customImageFolder: URL? { memory?.customImageFolder() }

    /// The user chose the file at `url` as the picture of the background. The folder it is in is
    /// remembered at once, whatever the file turns out to be. The file is read off the main
    /// thread; when it is a picture it is kept in memory, for this window and the windows that
    /// open next, and becomes the background. When it is not, the picture that there was, and the
    /// background, stay as they were, and `customImageStatus` says that it could not be read.
    /// Choosing again while a file is being read is the later file's: the answer of the earlier
    /// one is of no use.
    func chooseCustomImage(at url: URL) {
        memory?.setCustomImageFolder(url.deletingLastPathComponent())
        customImageRequest += 1
        let request = customImageRequest
        customImageStatus = .loading
        let load = customImageLoad
        Task { [weak self] in
            let picture = await load(url)
            self?.customImageArrived(picture, request: request)
        }
    }

    /// An answer to a request, which counts only when no later request has been made.
    private func customImageArrived(_ picture: CGImage?, request: Int) {
        guard request == customImageRequest else { return }
        guard let picture else {
            customImageStatus = .failed
            return
        }
        customImage = picture
        memory?.customImage = picture
        customImageStatus = .idle
        setDecorationBackground(.customImage)
    }

    /// How much room there is round the picture, in points, from 0 to 160: a number outside is
    /// taken as the nearest one inside.
    func setDecorationMargin(_ margin: Int) {
        guard !isBusy else { return }
        reframing { decorationStyle.margin = margin }
    }

    /// The radius of the corners of the picture, in points, from 0 to 32.
    func setDecorationCornerRadius(_ radius: Int) {
        guard !isBusy else { return }
        decorationStyle.cornerRadius = radius
    }

    /// How strong the shadow is, from 0 to 100.
    func setDecorationShadow(_ shadow: Int) {
        guard !isBusy else { return }
        decorationStyle.shadow = shadow
    }

    /// The button of the panel that brings the four settings back to what they are at first. The
    /// switch is not one of them, nor is the picture of the user's own that the custom swatch
    /// keeps (or the color of the user's own, which a later version may bring back), and the
    /// styles of the tools have no such button. The note of a file that could not be read ends.
    func resetDecoration() {
        guard !isBusy else { return }
        endNoteOfUnreadableFile()
        reframing {
            var standard = DecorationStyle.standard
            standard.customColor = decorationStyle.customColor
            decorationStyle = standard
        }
    }

    /// Asks for the wallpaper of the screen the window is on, which the panel shows and the
    /// decoration draws when the background is it. One that was got before is kept while the new
    /// one is on its way, and when it does not come. With no source there is none to be got: what
    /// the window began with stays, and nothing is a wallpaper that was never asked for.
    func refreshWallpaper() {
        guard let wallpaperSource else {
            if wallpaper == .notAsked { wallpaper = .unavailable }
            return
        }
        wallpaperRequest += 1
        let request = wallpaperRequest
        wallpaperAskedAt = now()
        wallpaper = .fetching(previous: wallpaper.image)
        Task { [weak self] in
            let image = await wallpaperSource()
            self?.wallpaperArrived(image, request: request)
        }
    }

    /// An answer to a request, which counts only when no later request has been made.
    private func wallpaperArrived(_ image: CGImage?, request: Int) {
        guard request == wallpaperRequest else { return }
        if let image {
            wallpaper = .ready(image)
        } else if let previous = wallpaper.image {
            wallpaper = .ready(previous)
        } else {
            wallpaper = .unavailable
        }
    }

    /// Runs `change`, which may move the frame: the decoration comes or goes, the margin
    /// changes, the crop tool begins or ends, the crop changes. When it did, the zoom that fits
    /// goes on fitting, and the canvas hears of it from `pictureChanges`.
    private func reframing(zoom requested: EditorZoom? = nil, _ change: () -> Void) {
        let before = frame
        change()
        let after = frame
        if after != before || requested != nil {
            zoom = (requested ?? zoom).viewportChanged(imageSize: after.size, viewport: viewport)
        }
        guard after != before else { return }
        pictureChanges.send(PictureChange(before: before, after: after))
    }

    /// Whether any of `annotation` is in the picture: what is wholly outside is not seen, so it
    /// is not hit and not selected. The box is grown by a point first, because a line is centered
    /// on the edge of its box: what only touches the picture from outside still has half of its
    /// line in it.
    private func isShown(_ annotation: Annotation) -> Bool {
        (annotation.kind == .text ? annotation.paintedBounds : annotation.box).insetBy(
            dx: -1, dy: -1
        ).intersects(picture)
    }

    // MARK: What there is

    var selectedAnnotation: Annotation? {
        selection.flatMap { id in annotations.first { $0.id == id } }
    }

    /// Whether closing the window loses something: the annotations are not saved anywhere else.
    /// The regions the automatic mosaic put on and the user has not touched are not something to
    /// lose: one click on the button brings them back.
    var hasAnnotations: Bool { annotations.contains { !$0.isAuto } }

    /// Whether closing the window loses something: annotations the user made, or a crop.
    var hasEdits: Bool { hasAnnotations || crop != nil || watermark.isPresent }

    /// How many regions the automatic mosaic put on that the user has not touched since (F-103).
    /// The button of the main bar shows it.
    var autoRegionCount: Int { annotations.filter(\.isAuto).count }

    /// The categories the smart mosaic lever currently covers.
    var smartSelectedCategories: Set<SensitiveCategory> { smartSettings.selectedCategories }

    /// How many targets each category has in this picture.
    var smartCounts: [SensitiveCategory: Int] { SmartMosaicModel.counts(smartTargets) }

    /// Whether a lever drag is under way.
    var isSmartLeverDragging: Bool { smartLeverBefore != nil }
    /// Whether the smart mosaic card is the card target. Part of the same state the tool cards
    /// use, so opening and closing it drives the same layout / size / fold path.
    @Published private(set) var isSmartCardOpen = false
    /// A press on the canvas: the smart card gives way to the canvas's own work.
    let canvasPresses = PassthroughSubject<Void, Never>()

    /// Whether the keyboard is for the words of a text: a text is being typed.
    var isEditingText: Bool { textEditing != nil }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var attributes: EditorAttributes {
        if isSmartCardOpen { return .smartMosaic }
        if tool == .watermark { return .watermark }
        if let editing = textEditing {
            return .controls(kind: .text, style: editing.annotation.style)
        }
        if let selected = selectedAnnotation {
            return .controls(kind: selected.kind, style: selected.style)
        }
        if let kind = tool.kind {
            return .controls(kind: kind, style: toolStyle(of: kind))
        }
        return .nothing
    }

    /// The look the tool of `kind` draws with next. For the spotlight the dim is the one the
    /// spotlights on the image have, when there are any: the picture has one dim, so the next
    /// spotlight does not bring another (and an undo that took the dim back does not leave the
    /// tool with the dim it had before).
    func toolStyle(of kind: AnnotationKind) -> AnnotationStyle {
        var style = toolStyles[kind] ?? kind.standardStyle
        if kind == .spotlight, let dim = dimOfTheSpotlights {
            style.dim = dim
        }
        return style
    }

    /// The dim all the spotlights on the image have, or nil when there are none.
    private var dimOfTheSpotlights: SpotlightDim? {
        annotations.first { $0.kind == .spotlight }?.style.dim
    }

    // MARK: Tools

    /// Another tool takes the selection off, and the selection of a crop with it: leaving the
    /// crop tool for another one is giving the crop up. The same tool again changes nothing.
    /// Either way a text that is being typed ends: a click on the bar is a click outside the text.
    func selectTool(_ tool: EditorTool) {
        guard !isBusy, drag == nil, adjusting == nil else { return }
        endTextEditing()
        endWatermarkText()
        guard tool != self.tool else { return }
        if tool == .crop { toolBeforeCrop = self.tool }
        switchTool(to: tool)
        if tool == .watermark { applyWatermarkHistoryIfNeeded() }
        selection = nil
        // The next window opens with the tool that the user chose last. The crop is a stop on the
        // way and not a tool to stay in: the memory leaves it out, and it ends with the tool from
        // before it, which is the one that stays remembered.
        memory?.setLastTool(tool)
    }

    /// A click on the button of `tool` in the bar. It does what `selectTool` does, and when the
    /// tool was on already puts away the layer of the attributes, or brings it back, as long as
    /// there is a layer to put away: a tool with nothing to set, the select tool with nothing
    /// selected and the crop tool, has none, and a click on it changes nothing. A click that ended
    /// the typing of a text did that and no more.
    func pressTool(_ tool: EditorTool) {
        guard !isBusy, drag == nil, adjusting == nil else { return }
        let wasTyping = isEditingText
        let wasOn = tool == self.tool
        let wasSmart = isSmartCardOpen
        if wasSmart { isSmartCardOpen = false }
        selectTool(tool)
        if wasSmart {
            isAttributeLayerFolded = false
            return
        }
        guard wasOn, !wasTyping else { return }
        switch attributes {
        case .controls, .watermark: isAttributeLayerFolded.toggle()
        default: break
        }
    }

    /// Whether the layer of the attributes is on the screen: there is something to show, and the
    /// user did not put it away.
    var isAttributeLayerShown: Bool {
        switch attributes {
        case .controls, .watermark: return !isAttributeLayerFolded
        case .smartMosaic: return true
        case .nothing: return false
        }
    }

    /// The smart mosaic button: opens or closes its card, as a tool button folds its card. It does
    /// not change the drawing tool. Closing gives the tool's card back with its own fold state.
    func pressSmartCard() {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return }
        endTextEditing()
        isSmartCardOpen.toggle()
    }

    /// Opens or closes the smart card without toggling, for the paths that end it (another tool,
    /// a selected object, a canvas press, Esc, the window closing).
    func setSmartCardOpen(_ open: Bool) {
        guard open != isSmartCardOpen else { return }
        isSmartCardOpen = open
    }

    private func switchTool(to tool: EditorTool, applyingCrop: Bool = false) {
        isSmartCardOpen = false
        if tool == .crop {
            cropViewportChanges.send(.remember)
            // A fitted patch of a long screenshot can be much larger than a fit of the
            // original. Use the same legible opening scale as a newly opened long image.
            let opening =
                crop != nil && zoom.mode == .fit
                ? EditorZoom.opening(
                    imageSize: imageSize, viewport: viewport, scrollerWidth: scrollerWidth)
                : zoom
            cropZoom = (zoom, opening)
            isDecorationPanelOpen = false
            reframing(zoom: opening) { self.tool = tool }
            restoreCropSelection()
        } else if self.tool == .crop {
            cropSelection = nil
            // Keep an explicit zoom made during a successful crop. A temporary opening
            // scale must not turn fit into a fixed zoom for the resulting picture.
            let restoreZoom = !applyingCrop || zoom == cropZoom?.opening
            reframing(zoom: restoreZoom ? cropZoom?.before : nil) { self.tool = tool }
            cropZoom = nil
            cropViewportChanges.send(applyingCrop ? .discard : .restore)
        } else {
            self.tool = tool
        }
    }

    // MARK: The mouse

    /// - Parameter clickCount: Which press of a series it is: 2 for the second of a double click,
    ///   which with the select tool types in a text again.
    func pointerDown(at point: CGPoint, clickCount: Int = 1) {
        canvasPresses.send()
        guard !isBusy, drag == nil, adjusting == nil else { return }
        // Trimming a final newline can reveal a hidden tip and move its temporary handle.
        // Capture the control the user actually saw before ending text input.
        let typingGrab = isEditingText ? chromeGrab(at: point) : nil
        endTextEditing()
        endWatermarkText()
        beforeDrag = annotations

        if tool == .watermark {
            selection = nil
            return
        }

        if tool == .crop {
            beginChoosing(at: point)
            return
        }

        // The handles and the edges of what is selected come first, with whatever tool.
        if let selected = selectedAnnotation, let grab = typingGrab ?? chromeGrab(at: point) {
            beginResizing(selected, grab: grab, at: point)
            return
        }

        if tool == .text {
            // A press makes a text or types in one that is there: there is nothing to drag.
            if let text = textAnnotation(at: point) {
                if text.box.contains(point) { beginEditing(text) } else { selection = text.id }
            } else {
                beginText(at: point)
            }
        } else if let kind = tool.kind {
            selection = nil
            let style = toolStyle(of: kind)
            if kind == .step {
                let number = nextStepNumber
                drag = .stamping(number: number, start: point, style: style)
                draft = AnnotationCreation.step(
                    id: nextID, number: number, style: style, at: point, to: point,
                    constrained: false, within: picture)
            } else if kind.isStroke {
                var points: [CGPoint] = []
                StrokeSampling.add(point, to: &points, within: picture)
                drag = .stroking(kind: kind, style: style, points: points)
            } else {
                drag = .drawing(kind: kind, start: point, style: style)
            }
        } else if let hit = annotationBody(at: point) {
            if hit.hitsTail(at: point) {
                selection = hit.id
            } else if clickCount == 2, hit.kind == .text {
                beginEditing(hit)
            } else {
                selection = hit.id
                drag = .moving(original: hit, from: point)
            }
        } else {
            selection = nil
        }
    }

    /// The text tool edits a body but only selects a tail. Both skip non-text objects.
    func textAnnotation(at point: CGPoint) -> Annotation? {
        annotations.last {
            $0.kind == .text && isShown($0) && ($0.box.contains(point) || $0.hitsTail(at: point))
        }
    }

    /// The annotation that a press with the select tool takes hold of at `point`: the topmost one
    /// within reach of the mouse. The cursor over it says so (M10.7), and nothing is drawn.
    func annotationBody(at point: CGPoint) -> Annotation? {
        annotations.last {
            isShown($0) && $0.isHit(at: point, tolerance: Self.hitReach / zoom.scale)
        }
    }

    /// What a press at `point` takes of the selected annotation, with whatever tool: a handle, or
    /// an edge of a shape. Nil with nothing selected, and anywhere else. The handles and the
    /// strips of the edges stand outside the shape, and so can be outside the region that the
    /// quick edit shows, which asks for this before it decides what a press is for.
    func chromeGrab(at point: CGPoint) -> ObjectChrome.Grab? {
        guard let selected = chromeAnnotation else { return nil }
        return ObjectChrome(
            of: selected, unit: 1 / zoom.scale, typing: isEditingText,
            visible: calloutBounds
        ).grab(at: point)
    }

    private func beginResizing(
        _ selected: Annotation, grab: ObjectChrome.Grab, at point: CGPoint
    ) {
        switch grab {
        case .handle(.calloutTip):
            drag = .pointing(original: selected, from: point)
            setActiveHandle(.calloutTip, pressed: true)
        case .handle(.textSize):
            drag = .sizing(
                original: selected, grab: Self.offset(from: point, to: .textSize, of: selected))
            setActiveHandle(.textSize, pressed: true)
        case .handle(let handle):
            drag = .resizing(
                original: selected, handle: handle,
                grab: Self.offset(from: point, to: handle, of: selected))
            setActiveHandle(handle, pressed: true)
        case .edge(let handle):
            // An edge is drawn with nothing: only the cursor says so.
            drag = .resizing(
                original: selected, handle: handle,
                grab: Self.offset(from: point, to: handle, of: selected))
            setActiveHandle(nil, pressed: false)
        }
    }

    /// How far the part of `annotation` that `handle` stands for is from `point`.
    private static func offset(
        from point: CGPoint, to handle: AnnotationHandle, of annotation: Annotation
    ) -> CGSize {
        let place: CGPoint
        switch handle {
        case .start: place = annotation.start
        case .end: place = annotation.end
        // The middle handle of an arrow is on its control point, or on the middle of the line
        // while it is straight (M11.11). Without this the offset would be nothing and the handle
        // would jump to the mouse.
        case .bend:
            place =
                annotation.bend
                ?? CGPoint(
                    x: (annotation.start.x + annotation.end.x) / 2,
                    y: (annotation.start.y + annotation.end.y) / 2)
        case .textSize: place = CGPoint(x: annotation.box.maxX, y: annotation.box.maxY)
        default: place = position(of: handle, in: annotation.box) ?? point
        }
        return CGSize(width: place.x - point.x, height: place.y - point.y)
    }

    private static func position(of handle: AnnotationHandle, in box: CGRect) -> CGPoint? {
        AnnotationHandle.positions(ofBox: box).first { $0.handle == handle }?.position
    }

    /// - Parameters:
    ///   - constrained: ⇧ is down: a square, a circle, or an arrow in a multiple of 45°; a handle
    ///     keeps the proportions, or puts the end of a line on a multiple of 45°. A pen or a
    ///     mosaic does not change with it.
    ///   - centered: ⌥ is down: a handle works from the middle. Only a handle takes it.
    func pointerDragged(to point: CGPoint, constrained: Bool, centered: Bool = false) {
        continueDrag(to: point, constrained: constrained, centered: centered, isLast: false)
    }

    private func continueDrag(
        to point: CGPoint, constrained: Bool, centered: Bool, isLast: Bool
    ) {
        guard let drag else { return }
        switch drag {
        case .drawing(let kind, let start, let style):
            draft = AnnotationCreation.make(
                id: nextID, kind: kind, style: style, from: start, to: point,
                constrained: constrained, within: picture)
        case .stamping(let number, let start, let style):
            draft = AnnotationCreation.step(
                id: nextID, number: number, style: style, at: start, to: point,
                constrained: constrained, within: picture)
        case .stroking(let kind, let style, var points):
            StrokeSampling.add(point, to: &points, within: picture, isLast: isLast)
            self.drag = .stroking(kind: kind, style: style, points: points)
            // ⇧ makes a highlighter's band straight (M12.7). The points the mouse went by are
            // kept, so letting ⇧ go brings the freehand band back.
            let drawn =
                constrained && kind == .highlight
                ? AnnotationCreation.straightStroke(
                    from: points.first ?? point, to: point, within: picture)
                : points
            draft = AnnotationCreation.stroke(id: nextID, kind: kind, style: style, through: drawn)
        case .pointing(let original, let from):
            var changed = original
            if point != from {
                changed.connectCallout(
                    to: AnnotationCreation.clamped(point, to: calloutBounds),
                    previous: selectedAnnotation?.callout?.side)
            }
            replace(changed)
        case .moving(let original, let from):
            replace(
                original.moved(
                    by: CGSize(width: point.x - from.x, height: point.y - from.y), within: picture,
                    previousSide: selectedAnnotation?.callout?.side))
        case .resizing(let original, let handle, let grab):
            replace(
                original.resized(
                    handle, to: point.shifted(by: grab), within: picture, proportional: constrained,
                    fromCenter: centered, unit: 1 / zoom.scale))
        case .sizing(let original, let grab):
            replace(Self.resized(text: original, to: point.shifted(by: grab)))
        case .choosing(let start):
            // Less than a click's worth of drag makes no selection, and leaves the one there.
            if let chosen = CropGeometry.selection(from: start, to: point, within: imageBounds) {
                cropSelection = chosen
            }
        case .carrying(let original, let from):
            cropSelection = CropGeometry.moved(
                original, by: CGSize(width: point.x - from.x, height: point.y - from.y),
                within: imageBounds)
        case .reshaping(let original, let handle, let grab):
            cropSelection = CropGeometry.resized(
                original, handle, to: point.shifted(by: grab), within: imageBounds,
                proportional: constrained, fromCenter: centered)
        }
    }

    /// `text` in the size that the mouse at `point` asks for, with the box measured again.
    private static func resized(text original: Annotation, to point: CGPoint) -> Annotation {
        let size = TextSizeDrag.size(at: point, of: original.box, from: original.style.textSize)
        guard size != original.style.textSize else { return original }
        var changed = original
        changed.style.textSize = size
        return measured(changed)
    }

    /// A press with the crop tool on: a handle of the selection changes it, its inside carries
    /// it, and anywhere else, a margin included, a new one begins there.
    private func beginChoosing(at point: CGPoint) {
        selectionBeforeDrag = cropSelection
        if let selected = cropSelection {
            let marks = FrameChrome(region: selected, unit: 1 / zoom.scale)
            if let handle = marks.grab(at: point) {
                let place = Self.position(of: handle, in: selected) ?? point
                drag = .reshaping(
                    original: selected, handle: handle,
                    grab: CGSize(width: place.x - point.x, height: place.y - point.y))
                setActiveHandle(handle, pressed: true)
                return
            }
            if selected.contains(point) {
                drag = .carrying(original: selected, from: point)
                return
            }
        }
        drag = .choosing(start: point)
    }

    func pointerUp(at point: CGPoint, constrained: Bool, centered: Bool = false) {
        guard drag != nil else { return }
        continueDrag(to: point, constrained: constrained, centered: centered, isLast: true)
        var sized = false
        if case .sizing = drag { sized = true }
        if let made = draft {
            annotations.append(made)
            // A shape stays selected, to be adjusted at once. A stroke is not: there is nothing
            // on it to adjust, and an outline round every scribble only gets in the way (L4,
            // 2026-11-25). The selection tool takes hold of it when it is wanted.
            if !made.kind.isStroke { selection = made.id }
            nextID += 1
            record(beforeDrag)
        } else if annotations != beforeDrag {
            record(beforeDrag)
            // What the handle of a text chose is also what the next text starts with, as with the
            // size set on the bar.
            if sized, let size = selectedAnnotation?.style.textSize {
                toolStyles[.text, default: AnnotationStyle()].textSize = size
            }
        }
        draft = nil
        drag = nil
        // The mouse is still where it is: on the handle it let go of, or not.
        setActiveHandle(nil, pressed: false)
        updateHover(at: point)
        settle()
    }

    /// Esc: ends the typing of a text, keeping it, or puts the drag in progress back as it was, or
    /// else takes the selection off.
    func escape() {
        guard !isBusy else { return }
        if isSmartCardOpen {
            isSmartCardOpen = false
            return
        }
        if textEditing != nil {
            endTextEditing()
        } else if drag != nil {
            cancelDrag()
            settle()
        } else {
            selection = nil
        }
    }

    private func cancelDrag() {
        switch drag {
        case .choosing, .carrying, .reshaping: cropSelection = selectionBeforeDrag
        default: break
        }
        annotations = beforeDrag
        draft = nil
        drag = nil
        setActiveHandle(nil, pressed: false)
    }

    // MARK: The handle under the mouse

    /// The mouse moved with no button down: the handle that it is on, if there is one, is drawn
    /// larger. It does nothing while a drag is going on, or the state is busy.
    func pointerMoved(to point: CGPoint) {
        guard drag == nil, !isBusy else { return }
        updateHover(at: point)
    }

    /// The mouse left the canvas.
    func pointerLeft() {
        guard drag == nil else { return }
        setActiveHandle(nil, pressed: false)
    }

    private func updateHover(at point: CGPoint) {
        var handle: AnnotationHandle?
        if tool == .crop {
            if let chosen = cropSelection {
                handle = FrameChrome(region: chosen, unit: 1 / zoom.scale).grab(at: point)
            }
        } else if case .handle(let found)? = chromeGrab(at: point) {
            handle = found
        }
        setActiveHandle(handle, pressed: false)
    }

    private func setActiveHandle(_ handle: AnnotationHandle?, pressed: Bool) {
        guard handle != activeHandle || pressed != isPressingHandle else { return }
        activeHandle = handle
        isPressingHandle = pressed
        activeHandleChanges.send()
    }

    private func replace(_ annotation: Annotation) {
        guard let index = annotations.firstIndex(where: { $0.id == annotation.id }) else { return }
        annotations[index] = annotation
    }

    // MARK: Text

    /// The words of the text being typed are `text` now, and the box is measured for them again.
    /// Nothing happens when they are the same, or when no text is being typed. Typing is not a
    /// step of the history; the text is one when it ends.
    func textChanged(to text: String) {
        guard var editing = textEditing, editing.annotation.text != text else { return }
        editing.annotation = Self.measured(editing.annotation, saying: text)
        show(editing)
    }

    /// Ends the typing of the text, keeping it, selected. The words lose the spaces and line
    /// breaks at their end, and a text with nothing else is dropped: a new one leaves nothing,
    /// and one that was edited again is deleted. All of it is one step of the history, if the
    /// annotations are not the same as they were; with no text being typed it does nothing.
    ///
    /// Everything that is not the typing ends it through here: another tool, a click on the
    /// canvas, Esc, undo, copy, export. The text is not lost to any of them. What waited for the
    /// typing to end (`whenIdle(_:)`) runs when it has.
    func endTextEditing() {
        finishTextEditing()
        settle()
    }

    /// `endTextEditing()` without running what waited for it: for undo and redo, which have
    /// something to do first.
    private func finishTextEditing() {
        guard let editing = textEditing else { return }
        let previewTarget = draft?.callout
        show(nil)

        let words = Self.withoutTrailingSpace(editing.annotation.text)
        var list = annotations
        var done: Annotation?
        if !words.isEmpty {
            var text = Self.measured(editing.annotation, saying: words).kept(within: picture)
            if text.callout == nil, let previewTarget {
                text.connectCallout(to: previewTarget.point, previous: previewTarget.side)
            }
            list.insert(text, at: min(editing.index ?? list.count, list.count))
            done = text
        }
        if list != editing.before { record(editing.before) }
        annotations = list
        selection = done?.id
        if done != nil, editing.index == nil { nextID += 1 }
    }

    /// A new text, with its top left corner where the press is, or at the edge of the image.
    private func beginText(at point: CGPoint) {
        let corner = CGPoint(
            x: min(max(point.x, picture.minX), picture.maxX),
            y: min(max(point.y, picture.minY), picture.maxY))
        let text = TextLayout.annotation(
            "", at: corner, style: toolStyle(of: .text), id: nextID)
        selection = nil
        show(TextEditing(annotation: text, index: nil, before: annotations))
    }

    /// Types in a text that is done: it leaves the list, and goes back to its place when it ends.
    private func beginEditing(_ text: Annotation) {
        guard let index = annotations.firstIndex(where: { $0.id == text.id }) else { return }
        let before = annotations
        annotations.remove(at: index)
        selection = nil
        show(TextEditing(annotation: text, index: index, before: before))
    }

    /// Puts the text in place, with the box behind its words as the draft: the canvas draws that,
    /// and the text view draws the words.
    private func show(_ editing: TextEditing?) {
        textEditing = editing
        draft = editing.map { editing in
            var chip = editing.annotation
            if chip.text.allSatisfy(\.isWhitespace) {
                chip.callout = nil
            } else {
                placeCalloutIfNeeded(&chip)
            }
            chip.text = ""
            return chip
        }
    }

    /// `text` saying `words`, if it is to, with the box that fits them. The top left corner is
    /// where it was.
    private static func measured(_ text: Annotation, saying words: String? = nil) -> Annotation {
        var result = text
        result.text = words ?? text.text
        let size = TextLayout.boxSize(of: result.text, size: text.style.textSize)
        result.end = text.start.shifted(by: size)
        if let target = text.callout, text.style.textBackground == .callout {
            result.connectCallout(to: target.point, previous: target.side)
        }
        return result
    }

    private func placeCalloutIfNeeded(_ text: inout Annotation) {
        guard text.style.textBackground == .callout, text.callout == nil else { return }
        text.connectCallout(to: CalloutGeometry.initialTip(for: text.box, within: calloutBounds))
    }

    private static func withoutTrailingSpace(_ words: String) -> String {
        var end = words.endIndex
        while end > words.startIndex, words[words.index(before: end)].isWhitespace {
            end = words.index(before: end)
        }
        return String(words[..<end])
    }

    // MARK: History

    /// A text that is being typed ends first, and the step it makes is the one that is undone.
    /// What waited for the typing to end runs after the undo, not before it: the step that is
    /// undone is the user's, and not a result that came in meanwhile.
    func undo() {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return }
        defer { settle() }
        finishTextEditing()
        endWatermarkText()
        nudging = nil
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot)
        restore(previous)
    }

    /// The same for what waited as with `undo()`; it would also end what could be redone.
    func redo() {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return }
        defer { settle() }
        finishTextEditing()
        endWatermarkText()
        nudging = nil
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot)
        restore(next)
    }

    /// What a step of the history would keep of the editor as it is.
    private var snapshot: Snapshot {
        Snapshot(annotations: annotations, crop: crop, smart: smartSettings, watermark: watermark)
    }

    /// The annotations and the crop of a step of the history. What was chosen for a crop and not
    /// made is given up with it, and so is a selection that is not in the picture any more.
    private func restore(_ step: Snapshot) {
        annotations = step.annotations
        smartSettings = step.smart
        watermark = step.watermark
        smartRevision += 1
        setCrop(step.crop)
        if tool == .crop { restoreCropSelection() }
        dropSelectionIfGone()
    }

    /// A new change ends what could be redone. `before` is the annotations as they were, with the
    /// crop as it is.
    private func record(_ before: [Annotation]) {
        record(before, smart: smartSettings)
    }

    /// A step with the smart choices as they were before the change.
    private func record(_ before: [Annotation], smart: SmartMosaicSettings) {
        undoStack.append(
            Snapshot(annotations: before, crop: crop, smart: smart, watermark: watermark))
        redoStack.removeAll()
        nudging = nil
    }

    /// A step of the history for a change of the watermark: the annotations as they are, and the
    /// watermark as it was before the change.
    private func recordWatermark(before: WatermarkSettings) {
        undoStack.append(
            Snapshot(annotations: annotations, crop: crop, smart: smartSettings, watermark: before))
        redoStack.removeAll()
        nudging = nil
    }

    /// What is selected, and not in the picture any more, is not selected.
    private func dropSelectionIfGone() {
        if let selected = selectedAnnotation, isShown(selected) { return }
        selection = nil
    }

    func deleteSelection() {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return }
        endTextEditing()
        guard let selected = selectedAnnotation else { return }
        record(annotations)
        annotations.removeAll { $0.id == selected.id }
        if let target = selected.autoTargetID {
            smartSettings.excluded.insert(target)
        }
        selection = nil
    }

    // MARK: The step counter

    /// The digit the next step marker gets (M12.3): one more than the largest already on the
    /// picture, or 1 with none. It is worked out, not stored, so undo, delete, paste, crop and
    /// renumbering all keep it consistent without a counter of its own. Markers outside the crop
    /// count too, so a crop does not change the numbers.
    var nextStepNumber: Int {
        (annotations.reduce(0) { max($0, $1.kind == .step ? ($1.number ?? 0) : 0) }) + 1
    }

    /// Gives the selected step marker another digit (M12.3): one step of the history, from 1 up.
    /// The other markers are not renumbered. With anything else selected, or no change, nothing.
    func setStepNumber(_ number: Int) {
        guard !isBusy, drag == nil, adjusting == nil, textEditing == nil,
            let selected = selectedAnnotation, selected.kind == .step,
            let index = annotations.firstIndex(of: selected),
            number >= 1, selected.number != number
        else { return }
        record(annotations)
        var changed = selected
        changed.number = number
        annotations[index] = changed
    }

    // MARK: The arrow keys

    /// An arrow key moves what is selected by `delta` image points: the selected annotation, and
    /// with none selected the selection that the crop tool has chosen. It does nothing while a
    /// text is typed, which keeps the arrow keys for itself, and does not push anything out of
    /// the picture.
    ///
    /// The steps of one annotation that follow each other soon (`nudgeMergeInterval`) are one
    /// step of the history, so that one undo takes back a row of presses. A press that moves
    /// nothing, at the edge of the picture, is not a step.
    ///
    /// - Returns: Whether something moved; for a key that did nothing, the window can let
    ///   another view have it.
    @discardableResult
    func nudge(by delta: CGSize) -> Bool {
        guard !isBusy, drag == nil, adjusting == nil, textEditing == nil else { return false }
        if tool == .crop {
            guard let chosen = cropSelection else { return false }
            let moved = CropGeometry.moved(chosen, by: delta, within: imageBounds)
            guard moved != chosen else { return false }
            cropSelection = moved
            return true
        }
        guard let selected = selectedAnnotation,
            let index = annotations.firstIndex(where: { $0.id == selected.id })
        else { return false }
        let moved = selected.moved(by: delta, within: picture)
        guard moved != selected else { return false }
        let time = now()
        if let last = nudging, last.id == selected.id,
            time.timeIntervalSince(last.at) <= Self.nudgeMergeInterval
        {
            annotations[index] = moved
        } else {
            record(annotations)
            annotations[index] = moved
        }
        nudging = (selected.id, time)
        return true
    }

    /// Whether an arrow key would do something now: an annotation is selected, or the crop tool
    /// has chosen a selection, and no text is typed. The window gives the key to what it is
    /// for otherwise.
    var canNudge: Bool {
        guard !isBusy, drag == nil, adjusting == nil, textEditing == nil else { return false }
        return tool == .crop ? cropSelection != nil : selectedAnnotation != nil
    }

    // MARK: Copy and paste of annotations

    /// ⌘C on a selected annotation keeps it for ⌘V. The annotation is kept as it was then, and
    /// `pasted` counts what has been made from it since.
    private struct Copied {
        let annotation: Annotation
        var pasted = 0
    }

    /// How far, in image points, a paste is from the annotation that was copied, towards the
    /// bottom right. Each paste after the first is one more step.
    static let pasteOffset: CGFloat = 20

    var canPaste: Bool { copied != nil }

    /// Keeps the selected annotation for `paste()`. The canvas and the history do not change, and
    /// nothing goes on the system clipboard. With nothing selected it does nothing, and what was
    /// copied before stays.
    func copySelection() {
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        guard let selected = selectedAnnotation else { return }
        copied = Copied(annotation: selected)
    }

    /// Adds a copy of what was copied, one more step towards the bottom right than the paste
    /// before, as far as the image allows, and selects it. One step of the history.
    ///
    /// The select tool comes on with it: a pasted copy is there to be put in its place, and with
    /// a drawing tool on, a drag on it would draw another annotation instead of moving it. The
    /// tool is not a step of the history, so undoing the paste does not bring the old tool back.
    func paste() {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return }
        endTextEditing()
        guard var copy = copied else { return }
        copy.pasted += 1
        copied = copy
        let offset = Self.pasteOffset * CGFloat(copy.pasted)
        let shifted = copy.annotation.moved(
            by: CGSize(width: offset, height: offset), within: picture)
        var pasted = shifted.with(id: nextID)
        if var target = copy.annotation.callout {
            target.point.x += shifted.start.x - copy.annotation.start.x
            target.point.y += shifted.start.y - copy.annotation.start.y
            pasted.callout = target
        }
        // The spotlights on the image have one dim, and a copy of one that had another takes it.
        if pasted.kind == .spotlight, let dim = dimOfTheSpotlights {
            pasted.style.dim = dim
        }
        record(annotations)
        // A region goes where the regions are, under the rest: it covers what is drawn before it.
        if pasted.kind == .region {
            annotations.insert(pasted, at: 0)
        } else {
            annotations.append(pasted)
        }
        nextID += 1
        selection = pasted.id
        switchTool(to: .select)
    }

    // MARK: Attributes

    /// Not for a mosaic, which has no color.
    func setColor(_ color: AnnotationColor) {
        changeStyle(appliesTo: \.usesColor) { $0.color = color }
    }

    /// Which shaft and head the arrow is drawn with (M11.12): the one selected, or the one the
    /// next arrow will have.
    func setArrowStyle(_ style: ArrowStyle) {
        changeStyle(appliesTo: \.usesArrowStyle) { $0.arrowStyle = style }
    }

    /// The width of a line, or the brush of a mosaic. Not for a text, which has a size instead.
    func setWidth(_ width: AnnotationWidth) {
        changeStyle(appliesTo: \.usesWidth) { $0.width = width }
    }

    /// How large the words of a text are, from 12 to 96 points. Only a text has a size; for the
    /// others this does nothing.
    func setTextSize(_ size: TextSize) {
        changeStyle(appliesTo: \.usesTextSize) { $0.textSize = size }
    }

    /// How large a step marker is (M12.3): the diameter of its circle, dragged on a block slider
    /// that counts in points. Only a step marker has a size; for the others this does nothing. A
    /// whole drag of the slider is one step of the history (`beginAdjusting()`/`endAdjusting()`).
    func setStepSize(_ size: StepSize) {
        changeStyle(appliesTo: \.usesStepSize) { $0.stepSize = size }
    }

    /// How wide the band of a highlighter is (M12.7); for the others this does nothing.
    func setHighlightWidth(_ width: HighlightWidth) {
        changeStyle(appliesTo: \.usesHighlightWidth) { $0.highlightWidth = width }
    }

    func setFilled(_ filled: Bool) {
        changeStyle(appliesTo: \.canFill) { $0.isFilled = filled }
    }

    func setTextBackground(_ background: TextBackground) {
        changeStyle(appliesTo: \.hasBackground) { $0.textBackground = background }
    }

    /// Only a mosaic has an effect; for the others this does nothing.
    func setEffect(_ effect: MosaicEffect) {
        changeStyle(appliesTo: \.usesEffect) { $0.effect = effect }
    }

    /// Only a mosaic has a strength; for the others this does nothing.
    func setStrength(_ strength: MosaicStrength) {
        changeStyle(appliesTo: \.usesEffect) { $0.strength = strength }
    }

    /// How dark the picture is outside the spotlights. There is one dim for all of them, so this
    /// changes every spotlight on the image, and what the next one starts with; with a spotlight
    /// selected, or the spotlight tool on and nothing selected. It is one step of the history
    /// when some spotlight had another dim (one for a whole drag of the slider, see
    /// `beginAdjusting()`); with none on the image, or all of them dimmed so already, there is
    /// none. For anything else this does nothing.
    func setDim(_ dim: SpotlightDim) {
        guard !isBusy, drag == nil, textEditing == nil else { return }
        let kind = selectedAnnotation?.kind ?? tool.kind
        guard kind?.usesDim == true else { return }
        toolStyles[.spotlight, default: AnnotationStyle()].dim = dim
        guard annotations.contains(where: { $0.kind == .spotlight && $0.style.dim != dim }) else {
            return
        }
        recordStyleStep()
        annotations = annotations.map { annotation in
            guard annotation.kind == .spotlight else { return annotation }
            var changed = annotation
            changed.style.dim = dim
            return changed
        }
    }

    // MARK: Sliders

    /// A drag of a slider of the card begins (M10.8): the press on it. Every percent that the
    /// slider goes through is a change of style, and the whole drag is to be one step of the
    /// history and one write of what is remembered, so until `endAdjusting()` the changes of
    /// style make a step at the first of them only and write nothing, and undo and redo wait, and
    /// so do what else changes the annotations, the selection or the tool: a press on the canvas,
    /// another tool, Delete, paste and the arrow keys, as they do in a drag of the canvas.
    /// It does nothing while Copy or Save is on, or in the middle of a drag of the canvas.
    func beginAdjusting() {
        guard !isBusy, drag == nil, adjusting == nil else { return }
        adjusting = Adjusting(
            annotations: annotations, redoStack: redoStack, toolStyles: toolStyles,
            watermark: watermark)
    }

    /// The drag of the slider ends: the release, or the slider going away in the middle of it.
    /// What the drag changed is written to what is remembered, and when it ended where it began
    /// there is no step of the history to show for it.
    func endAdjusting() {
        guard let finished = adjusting else { return }
        adjusting = nil
        if finished.hasStep, annotations == finished.annotations,
            watermark == finished.watermark,
            undoStack.last
                == Snapshot(
                    annotations: finished.annotations, crop: crop, smart: smartSettings,
                    watermark: finished.watermark)
        {
            undoStack.removeLast()
            redoStack = finished.redoStack
        }
        rememberToolStyles(changedFrom: finished.toolStyles)
        if watermark != finished.watermark { memory?.setWatermark(watermark) }
        settle()
    }

    /// Whether a drag of a slider is going on.
    var isAdjusting: Bool { adjusting != nil }

    /// The step of the history for a change of style of what is selected: the annotations as
    /// they are before the change. In a drag of a slider it is made by the first change, and the
    /// ones that follow change what the first step undoes.
    private func recordStyleStep() {
        if adjusting != nil {
            guard adjusting?.hasStep == false else { return }
            adjusting?.hasStep = true
        }
        record(annotations)
    }

    /// Changes the text that is being typed, or else the selected annotation, which can be undone.
    /// What changed, and only that, is also what the next annotation of this kind starts with.
    /// With nothing selected it is the drawing tool that gets the change.
    ///
    /// The change of a text that is being typed is not a step of the history: the text is one
    /// when it ends. The size of a text changes its box, and the box is kept in the image.
    ///
    /// - Parameter appliesTo: Which kinds the change is for; for the others it does nothing, and
    ///   leaves no step in the history. By default it is for all of them.
    private func changeStyle(
        appliesTo: (AnnotationKind) -> Bool = { _ in true },
        _ change: (inout AnnotationStyle) -> Void
    ) {
        guard !isBusy, drag == nil else { return }
        if let editing = textEditing {
            guard appliesTo(.text) else { return }
            change(&toolStyles[.text, default: AnnotationStyle()])
            var style = editing.annotation.style
            change(&style)
            guard style != editing.annotation.style else { return }
            var edited = editing
            edited.annotation.style = style
            edited.annotation = Self.measured(edited.annotation)
            show(edited)
        } else if let selected = selectedAnnotation,
            let index = annotations.firstIndex(of: selected)
        {
            guard appliesTo(selected.kind) else { return }
            change(&toolStyles[selected.kind, default: AnnotationStyle()])
            var style = selected.style
            change(&style)
            guard style != selected.style else { return }
            recordStyleStep()
            var changed = selected
            changed.style = style
            // A region whose look the user changed is no longer the automatic mosaic's.
            changed.isAuto = false
            if selected.kind == .text {
                changed = Self.measured(changed).kept(within: picture)
                placeCalloutIfNeeded(&changed)
            }
            annotations[index] = changed
        } else if let kind = tool.kind {
            guard appliesTo(kind) else { return }
            change(&toolStyles[kind, default: AnnotationStyle()])
        }
    }

    // MARK: Watermark

    /// Whether there is a watermark to draw and to export. Only the stripped text decides it.
    var isWatermarkPresent: Bool { watermark.isPresent }

    /// The words as the user types them, for the field and the live preview. It is not a step of
    /// the history and not written to the memory: the typing is one when it ends.
    func watermarkTextLive(_ raw: String) {
        guard !isBusy else { return }
        if watermarkTextStart == nil { watermarkTextStart = watermark }
        watermark.text = String(raw.prefix(WatermarkSettings.textLimit))
    }

    /// Ends the typing of the watermark's words: one step of the history and one write of the
    /// memory if they changed. The field losing the keyboard, the card folding, another tool, a
    /// press on the canvas and an export all end it.
    func endWatermarkText() {
        guard let start = watermarkTextStart else { return }
        watermarkTextStart = nil
        guard watermark != start else { return }
        recordWatermark(before: start)
        memory?.setWatermark(watermark)
    }

    /// The density lever: sparse or dense. A click is one step of the history and is remembered
    /// at once, as the color is; a drag previews and commits one step when it ends.
    func setWatermarkDensity(_ density: WatermarkDensity) {
        beginWatermarkDensityDrag()
        previewWatermarkDensity(density)
        endWatermarkDensityDrag()
    }

    private var densityDragBefore: WatermarkSettings?

    /// Whether a drag of the density lever is under way: the same contract as the smart mosaic's
    /// lever, so history and the keyboard wait for it and Esc puts it back.
    var isWatermarkDensityDragging: Bool { densityDragBefore != nil }

    func beginWatermarkDensityDrag() {
        guard !isBusy, drag == nil, adjusting == nil, densityDragBefore == nil else { return }
        endWatermarkText()
        densityDragBefore = watermark
    }

    /// Esc during a drag: the watermark goes back to what it was, no step, no write.
    func cancelWatermarkDensityDrag() {
        guard let before = densityDragBefore else { return }
        densityDragBefore = nil
        watermark = before
    }

    func previewWatermarkDensity(_ density: WatermarkDensity) {
        guard !isBusy else { return }
        watermark.density = density
    }

    func endWatermarkDensityDrag() {
        guard let before = densityDragBefore else { return }
        densityDragBefore = nil
        guard watermark != before else { return }
        recordWatermark(before: before)
        memory?.setWatermark(watermark)
        settle()
    }

    /// A color of the palette. It is one step of the history and is remembered at once.
    func setWatermarkColor(_ color: AnnotationColor) {
        guard !isBusy, drag == nil else { return }
        endWatermarkText()
        guard watermark.color != color else { return }
        let before = watermark
        watermark.color = color
        recordWatermark(before: before)
        memory?.setWatermark(watermark)
    }

    /// The opacity, in percent. A whole drag of the slider is one step (`beginAdjusting()`); a
    /// single change is one step and is remembered at once.
    func setWatermarkOpacity(_ percent: Int) {
        guard !isBusy, drag == nil else { return }
        let value = min(
            max(percent, WatermarkSettings.opacityRange.lowerBound),
            WatermarkSettings.opacityRange.upperBound)
        guard watermark.opacity != value else { return }
        recordStyleStep()
        watermark.opacity = value
        if adjusting == nil { memory?.setWatermark(watermark) }
    }

    /// The first click of the watermark tool on this picture applies what is remembered, once.
    /// Reopening the card does not apply it again, even after an undo took it off.
    private func applyWatermarkHistoryIfNeeded() {
        guard !watermarkHistoryApplied else { return }
        watermarkHistoryApplied = true
        guard let memory else { return }
        let remembered = memory.watermark()
        guard remembered != watermark else { return }
        let before = watermark
        watermark = remembered
        recordWatermark(before: before)
    }

    // MARK: Crop

    private func restoreCropSelection() {
        setActiveHandle(nil, pressed: false)
        cropSelection = crop
        if let crop { cropViewportChanges.send(.reveal(crop)) }
    }

    /// Confirm the current choice. An empty choice just leaves the tool.
    func applyCrop() {
        guard !isBusy, drag == nil, tool == .crop else { return }
        if let cropSelection {
            crop(to: cropSelection)
        } else {
            cancelCrop()
        }
    }

    func cancelCrop() {
        guard !isBusy, drag == nil, tool == .crop else { return }
        switchTool(to: toolBeforeCrop)
    }

    /// Replace the crop in original image coordinates. Commit before leaving the tool so
    /// the canvas goes straight from the full screenshot to its final, decorated frame.
    func crop(to rectangle: CGRect) {
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        let cut = CropGeometry.aligned(rectangle, scale: pixelScale, within: imageBounds)
        let changed = cut != picture
        if changed {
            record(annotations)
            setCrop(cut == imageBounds ? nil : cut)
            dropSelectionIfGone()
        }
        if tool == .crop { switchTool(to: toolBeforeCrop, applyingCrop: changed) }
    }

    /// Puts the crop where it is to be, which is not a step of the history: whatever changes it
    /// has made one, or is taking one back. A zoom that fits goes on fitting the picture.
    private func setCrop(_ cut: CGRect?) {
        guard cut != crop else { return }
        reframing { crop = cut }
    }

    // MARK: Zoom

    func zoomIn() {
        zoom = zoom.zoomedIn()
    }

    func zoomOut() {
        zoom = zoom.zoomedOut()
    }

    func fitToWindow() {
        zoom = .fit(imageSize: frame.size, viewport: viewport)
    }

    func actualSize() {
        zoom = .actualSize
    }

    /// The click on the percentage: from fit to 100%, from anything else back to fit.
    func toggleFit() {
        zoom = zoom.toggled(imageSize: frame.size, viewport: viewport)
    }

    /// The window changed size: a fit follows it, a scale the user chose stays.
    func viewportChanged(to viewport: CGSize) {
        self.viewport = viewport
        zoom = zoom.viewportChanged(imageSize: frame.size, viewport: viewport)
    }

    /// The user zoomed with the trackpad: that is a scale they chose.
    func userZoomed(to scale: CGFloat) {
        zoom = .fixed(scale)
    }

    // MARK: Export

    /// Copy or Save starts. A text that is being typed ends first, and a drag in progress is put
    /// back.
    func beginExport() {
        endTextEditing()
        endWatermarkText()
        endWatermarkDensityDrag()
        if drag != nil { cancelDrag() }
        isBusy = true
        // A drag of a slider that is on ends here, and the changes that it still makes do not
        // come in: the state is busy.
        endAdjusting()
    }

    func endExport() {
        isBusy = false
        settle()
    }

    // MARK: The automatic mosaic

    /// How a region that the automatic mosaic puts on looks: pixels, as strong as they go. Covering
    /// is what it is for, and a weak blur can leave the words readable (F-103, assumption 4).
    static let autoRegionStyle = AnnotationStyle(effect: .pixelate, strength: .strong)

    /// Puts a region on each of the rectangles of `found`, in image points: the part of it that is
    /// in the image, and not where mosaics and regions cover most of it already (`RegionCoverage`).
    /// They go under all the other annotations, and the selection and the tool stay. All of them
    /// are one step of the history, and with nothing to put on there is no step. A text that is
    /// being typed ends first.
    ///
    /// It does nothing in the middle of a drag, or while Copy or Save is on. A result of
    /// detection can come in at any time, and goes on the image through `whenIdle(_:)`.
    ///
    /// - Returns: How many regions were put on.
    @discardableResult
    func addAutoRegions(_ found: [CGRect]) -> Int {
        guard !isBusy, drag == nil else { return 0 }
        endTextEditing()
        let wanted = RegionCoverage.uncovered(
            found.map { $0.intersection(imageBounds) }, by: annotations)
        guard !wanted.isEmpty else { return 0 }

        var regions: [Annotation] = []
        for rect in wanted {
            regions.append(
                Annotation(
                    id: nextID, kind: .region, start: rect.origin,
                    end: CGPoint(x: rect.maxX, y: rect.maxY), style: Self.autoRegionStyle,
                    isAuto: true))
            nextID += 1
        }
        record(annotations)
        annotations.insert(contentsOf: regions, at: 0)
        return regions.count
    }

    /// Takes off the regions the automatic mosaic put on that the user has not touched since: one
    /// step of the history, and none if there are none. What the user made or changed stays. A
    /// text that is being typed ends first.
    func clearAutoRegions() {
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        guard annotations.contains(where: \.isAuto) else { return }
        record(annotations)
        annotations.removeAll(where: \.isAuto)
        dropSelectionIfGone()
    }

    // MARK: The smart mosaic choices

    /// The settings a new session starts with, from memory. Only before anything was found.
    func initializeSmart(_ settings: SmartMosaicSettings) {
        guard smartTargets.isEmpty else { return }
        smartSettings = settings
    }

    /// Chooses a lever position. A first entry into custom takes the combination that was in
    /// effect, or the fallback when the session was off. One step of the history.
    @discardableResult
    func selectSmartPreset(_ preset: SmartPreset, customFallback: Set<SensitiveCategory>) -> Bool {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            densityDragBefore == nil
        else { return false }
        endTextEditing()
        record(annotations)
        let previous = smartSettings.selectedCategories
        if preset == .custom && smartSettings.custom == nil {
            smartSettings.custom = previous.isEmpty ? customFallback : previous
        }
        smartSettings.preset = preset
        syncSmartRegions(recordStep: false)
        return true
    }

    /// Toggles one category of the custom combination. One step of the history.
    @discardableResult
    func toggleSmartCategory(_ category: SensitiveCategory) -> Bool {
        guard !isBusy, drag == nil, adjusting == nil, smartLeverBefore == nil,
            smartSettings.preset == .custom
        else { return false }
        endTextEditing()
        record(annotations)
        var custom = smartSettings.custom ?? smartSettings.selectedCategories
        if custom.contains(category) {
            custom.remove(category)
        } else {
            custom.insert(category)
        }
        smartSettings.custom = custom
        syncSmartRegions(recordStep: false)
        return true
    }

    /// A lever drag begins: the state before it is kept for release or Esc.
    func beginSmartLeverDrag() {
        guard smartLeverBefore == nil, !isBusy, drag == nil, adjusting == nil else { return }
        smartLeverBefore = (annotations, smartSettings)
    }

    /// A lever drag previews a position without a step of the history and without memory.
    func previewSmartPreset(_ preset: SmartPreset, customFallback: Set<SensitiveCategory>) {
        guard smartLeverBefore != nil else { return }
        let previous = smartSettings.selectedCategories
        if preset == .custom && smartSettings.custom == nil {
            smartSettings.custom = previous.isEmpty ? customFallback : previous
        }
        smartSettings.preset = preset
        syncSmartRegions(recordStep: false)
    }

    /// A lever drag ends: release makes one step from the state before the drag; Esc restores it.
    func endSmartLeverDrag(commit: Bool) {
        guard let before = smartLeverBefore else { return }
        smartLeverBefore = nil
        if commit {
            if annotations != before.annotations || smartSettings != before.settings {
                record(before.annotations, smart: before.settings)
            }
        } else {
            annotations = before.annotations
            smartSettings = before.settings
            dropSelectionIfGone()
        }
        settle()
    }

    /// What a detection found. The regions it puts on are one step when they change the picture.
    func setSmartTargets(_ targets: [SmartTarget]) {
        smartTargets = targets
        syncSmartRegions(recordStep: true)
    }

    /// The picture of the editing changed: the old targets and exclusions are of no use. The
    /// lever position stays; the regions go without a step of the history.
    func resetSmartTargets() {
        smartTargets = []
        smartSettings.excluded = []
        syncSmartRegions(recordStep: false)
    }

    /// Makes the untouched automatic regions agree with the lever, the custom combination and the
    /// exclusions. What the user made or changed stays.
    private func syncSmartRegions(recordStep: Bool) {
        let before = annotations
        let selected = smartSettings.selectedCategories
        let kept = annotations.filter { !$0.isAuto }
        var added: [Annotation] = []
        if !selected.isEmpty {
            for target in smartTargets {
                guard !smartSettings.excluded.contains(target.id),
                    !target.categories.isDisjoint(with: selected)
                else { continue }
                let rect = target.rect.intersection(imageBounds)
                guard !rect.isNull, !rect.isEmpty else { continue }
                guard !RegionCoverage.uncovered([rect], by: kept + added).isEmpty else {
                    continue
                }
                added.append(
                    Annotation(
                        id: nextID, kind: .region, start: rect.origin,
                        end: CGPoint(x: rect.maxX, y: rect.maxY), style: Self.autoRegionStyle,
                        isAuto: true, autoTargetID: target.id))
                nextID += 1
            }
        }
        let new = added + kept
        guard new != annotations else { return }
        if recordStep { record(before) }
        annotations = new
        dropSelectionIfGone()
    }

    /// Runs `action` at once if nothing is going on that the annotations must not change under: a
    /// drag, a text being typed, Copy or Save. Otherwise it runs as soon as that is over. What
    /// waits runs in the order it came, each once.
    ///
    /// The result of detection goes on the image through here. Put on in the middle of a drag it
    /// would shift the annotation the drag is holding, and in the middle of typing the place a
    /// text goes back to.
    func whenIdle(_ action: @escaping @MainActor () -> Void) {
        waiting.append(action)
        settle()
    }

    private var isIdle: Bool {
        !isBusy && drag == nil && textEditing == nil && adjusting == nil
            && smartLeverBefore == nil && densityDragBefore == nil
    }

    /// Runs what waits, one after the other, as long as the state is idle: one of them may start
    /// something that is not (a Copy), and the rest wait for the end of that. What runs here can
    /// end a text or ask for a drag to be put back, and that does not run the rest from inside it:
    /// the order stays the order it came in.
    private func settle() {
        guard !isSettling else { return }
        isSettling = true
        defer { isSettling = false }
        while isIdle, !waiting.isEmpty {
            waiting.removeFirst()()
        }
    }
}
