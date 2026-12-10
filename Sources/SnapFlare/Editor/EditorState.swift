import Combine
import CoreGraphics

/// Which tool the next drag on the canvas uses. The raw value is the name the catalog uses:
/// `editor.tool.<raw value>`.
enum EditorTool: String, Sendable, CaseIterable {
    case select
    case arrow
    case line
    case rectangle
    case ellipse
    case pen
    case spotlight
    case text
    case mosaic

    /// What the tool draws; nil for the one that selects.
    var kind: AnnotationKind? {
        switch self {
        case .select: nil
        case .arrow: .arrow
        case .line: .line
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .pen: .pen
        case .spotlight: .spotlight
        case .text: .text
        case .mosaic: .mosaic
        }
    }
}

/// What the attribute bar shows.
enum EditorAttributes: Equatable, Sendable {
    /// Nothing to set: the selection tool with nothing selected. The bar shows a line of help.
    case hint
    /// The look of what is selected, or of what the tool draws next, or of the text that is being
    /// typed. What of the style there is to set depends on the kind: `AnnotationKind.usesColor`,
    /// `usesWidth`, `usesTextSize`, `canFill`, `hasBackground`, `usesEffect` and `usesDim`.
    case controls(kind: AnnotationKind, style: AnnotationStyle)
}

/// Everything that changes while an image is edited (F-005): the annotations, the tool, the
/// selection, the history, the zoom. The canvas and the bars only show it and report what the
/// user did; the rules are here, where they can be tested without a window.
///
/// Coordinates are image points (see `Annotation`).
@MainActor
final class EditorState: ObservableObject {
    /// How near the mouse has to be, in points of the screen, to hit an annotation. In points of
    /// the image it is less when zoomed in and more when zoomed out, so it feels the same.
    static let hitReach: CGFloat = 6
    /// The same for taking hold of a handle.
    static let handleReach: CGFloat = 7

    let imageSize: CGSize

    @Published private(set) var tool: EditorTool = .arrow
    /// The annotations from the bottom to the top.
    @Published private(set) var annotations: [Annotation] = []
    /// What the drag in progress would make, drawn while the mouse is still down. While a text is
    /// typed it is the box behind its words, which the text view in the canvas does not draw.
    ///
    /// It changes with every move of the mouse, and only the canvas shows it, so it does not wake
    /// everything that looks at the state, the bars among it: the canvas hears of it from
    /// `draftChanges`, with what it was and what it is.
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
    /// like `draft`, it does not wake the bars: the canvas hears of it from `textEditingChanges`,
    /// after it has.
    private(set) var textEditing: TextEditing? {
        didSet { textEditingChanges.send() }
    }

    let textEditingChanges = PassthroughSubject<Void, Never>()
    @Published private(set) var selection: Annotation.ID?
    @Published private(set) var zoom: EditorZoom
    /// True from the start of Copy or Save until it is over: nothing can be changed meanwhile.
    @Published private(set) var isBusy = false
    /// What the next annotation of each kind looks like.
    @Published private var toolStyles: [AnnotationKind: AnnotationStyle]
    @Published private var undoStack: [[Annotation]] = []
    @Published private var redoStack: [[Annotation]] = []

    private var viewport: CGSize
    private var nextID: Annotation.ID = 1
    /// What ⌘C kept, for ⌘V. It belongs to this window and ends with it.
    private var copied: Copied?
    private var drag: Drag?
    /// The annotations when the drag began: the history gets them if the drag changed anything,
    /// and Esc puts them back.
    private var beforeDrag: [Annotation] = []
    /// What waits for the state to be idle: see `whenIdle(_:)`.
    private var waiting: [@MainActor () -> Void] = []
    private var isSettling = false

    private enum Drag {
        case drawing(kind: AnnotationKind, start: CGPoint, style: AnnotationStyle)
        /// A pen or a mosaic: the points of the stroke so far.
        case stroking(kind: AnnotationKind, style: AnnotationStyle, points: [CGPoint])
        case moving(original: Annotation, from: CGPoint)
        case resizing(original: Annotation, handle: AnnotationHandle)
    }

    /// - Parameter viewport: The room for the canvas in the window, which the zoom that fits the
    ///   whole image is worked out from.
    init(imageSize: CGSize, viewport: CGSize = .zero) {
        self.imageSize = imageSize
        self.viewport = viewport
        zoom = .fit(imageSize: imageSize, viewport: viewport)
        toolStyles = Dictionary(
            uniqueKeysWithValues: AnnotationKind.allCases.map { ($0, AnnotationStyle()) })
    }

    private var imageBounds: CGRect { CGRect(origin: .zero, size: imageSize) }

    // MARK: What there is

    var selectedAnnotation: Annotation? {
        selection.flatMap { id in annotations.first { $0.id == id } }
    }

    /// Whether closing the window loses something: the annotations are not saved anywhere else.
    /// The regions the automatic mosaic put on and the user has not touched are not something to
    /// lose: one click on the button brings them back.
    var hasAnnotations: Bool { annotations.contains { !$0.isAuto } }

    /// How many regions the automatic mosaic put on that the user has not touched since (F-103).
    /// The button of the main bar shows it.
    var autoRegionCount: Int { annotations.filter(\.isAuto).count }

    /// Whether the keyboard is for the words of a text: a text is being typed.
    var isEditingText: Bool { textEditing != nil }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var attributes: EditorAttributes {
        if let editing = textEditing {
            return .controls(kind: .text, style: editing.annotation.style)
        }
        if let selected = selectedAnnotation {
            return .controls(kind: selected.kind, style: selected.style)
        }
        if let kind = tool.kind {
            return .controls(kind: kind, style: toolStyle(of: kind))
        }
        return .hint
    }

    /// The look the tool of `kind` draws with next. For the spotlight the dim is the one the
    /// spotlights on the image have, when there are any: the picture has one dim, so the next
    /// spotlight does not bring another (and an undo that took the dim back does not leave the
    /// tool with the dim it had before).
    func toolStyle(of kind: AnnotationKind) -> AnnotationStyle {
        var style = toolStyles[kind] ?? AnnotationStyle()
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

    /// Another tool takes the selection off. The same tool again changes nothing. Either way a
    /// text that is being typed ends: a click on the bar is a click outside the text.
    func selectTool(_ tool: EditorTool) {
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        guard tool != self.tool else { return }
        self.tool = tool
        selection = nil
    }

    // MARK: The mouse

    /// - Parameter clickCount: Which press of a series it is: 2 for the second of a double click,
    ///   which with the select tool types in a text again.
    func pointerDown(at point: CGPoint, clickCount: Int = 1) {
        guard !isBusy, drag == nil else { return }
        // A press on the canvas ends the typing of a text, and then does what it does.
        endTextEditing()
        beforeDrag = annotations
        let scale = zoom.scale

        // The handles of what is selected come first, with whatever tool.
        if let selected = selectedAnnotation,
            let handle = selected.handle(at: point, radius: Self.handleReach / scale)
        {
            drag = .resizing(original: selected, handle: handle)
            return
        }

        if tool == .text {
            // A press makes a text or types in one that is there: there is nothing to drag.
            if let text = annotations.last(where: { $0.kind == .text && $0.box.contains(point) }) {
                beginEditing(text)
            } else {
                beginText(at: point)
            }
        } else if let kind = tool.kind {
            selection = nil
            let style = toolStyle(of: kind)
            if kind.isStroke {
                var points: [CGPoint] = []
                StrokeSampling.add(point, to: &points, within: imageBounds)
                drag = .stroking(kind: kind, style: style, points: points)
            } else {
                drag = .drawing(kind: kind, start: point, style: style)
            }
        } else if let hit = annotations.last(where: {
            $0.isHit(at: point, tolerance: Self.hitReach / scale)
        }) {
            if clickCount == 2, hit.kind == .text {
                beginEditing(hit)
            } else {
                selection = hit.id
                drag = .moving(original: hit, from: point)
            }
        } else {
            selection = nil
        }
    }

    /// - Parameter constrained: ⇧ is down: a square, a circle, or an arrow in a multiple of 45°. A
    ///   pen or a mosaic does not change with it.
    func pointerDragged(to point: CGPoint, constrained: Bool) {
        continueDrag(to: point, constrained: constrained, isLast: false)
    }

    private func continueDrag(to point: CGPoint, constrained: Bool, isLast: Bool) {
        guard let drag else { return }
        switch drag {
        case .drawing(let kind, let start, let style):
            draft = AnnotationCreation.make(
                id: nextID, kind: kind, style: style, from: start, to: point,
                constrained: constrained, within: imageBounds)
        case .stroking(let kind, let style, var points):
            StrokeSampling.add(point, to: &points, within: imageBounds, isLast: isLast)
            self.drag = .stroking(kind: kind, style: style, points: points)
            draft = AnnotationCreation.stroke(id: nextID, kind: kind, style: style, through: points)
        case .moving(let original, let from):
            replace(
                original.moved(
                    by: CGSize(width: point.x - from.x, height: point.y - from.y),
                    within: imageBounds))
        case .resizing(let original, let handle):
            replace(original.resized(handle, to: point, within: imageBounds))
        }
    }

    func pointerUp(at point: CGPoint, constrained: Bool) {
        guard drag != nil else { return }
        continueDrag(to: point, constrained: constrained, isLast: true)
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
        }
        draft = nil
        drag = nil
        settle()
    }

    /// Esc: ends the typing of a text, keeping it, or puts the drag in progress back as it was, or
    /// else takes the selection off.
    func escape() {
        guard !isBusy else { return }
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
        annotations = beforeDrag
        draft = nil
        drag = nil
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
        show(nil)

        let words = Self.withoutTrailingSpace(editing.annotation.text)
        var list = annotations
        var done: Annotation?
        if !words.isEmpty {
            let text = Self.measured(editing.annotation, saying: words).kept(within: imageBounds)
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
            x: min(max(point.x, 0), imageSize.width), y: min(max(point.y, 0), imageSize.height))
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
            chip.text = ""
            return chip
        }
    }

    /// `text` saying `words`, if it is to, with the box that fits them. The top left corner is
    /// where it was.
    private static func measured(_ text: Annotation, saying words: String? = nil) -> Annotation {
        TextLayout.annotation(
            words ?? text.text, at: text.start, style: text.style, id: text.id)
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
        guard !isBusy, drag == nil else { return }
        defer { settle() }
        finishTextEditing()
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
        dropSelectionIfGone()
    }

    /// The same for what waited as with `undo()`; it would also end what could be redone.
    func redo() {
        guard !isBusy, drag == nil else { return }
        defer { settle() }
        finishTextEditing()
        guard let next = redoStack.popLast() else { return }
        undoStack.append(annotations)
        annotations = next
        dropSelectionIfGone()
    }

    /// A new change ends what could be redone.
    private func record(_ before: [Annotation]) {
        undoStack.append(before)
        redoStack.removeAll()
    }

    private func dropSelectionIfGone() {
        if selectedAnnotation == nil { selection = nil }
    }

    func deleteSelection() {
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        guard let selected = selectedAnnotation else { return }
        record(annotations)
        annotations.removeAll { $0.id == selected.id }
        selection = nil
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
        guard !isBusy, drag == nil else { return }
        endTextEditing()
        guard var copy = copied else { return }
        copy.pasted += 1
        copied = copy
        let offset = Self.pasteOffset * CGFloat(copy.pasted)
        let shifted = copy.annotation.moved(
            by: CGSize(width: offset, height: offset), within: imageBounds)
        var pasted = shifted.with(id: nextID)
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
        tool = .select
    }

    // MARK: Attributes

    /// Not for a mosaic, which has no color.
    func setColor(_ color: AnnotationColor) {
        changeStyle(appliesTo: \.usesColor) { $0.color = color }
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

    /// Only a rectangle or an ellipse can be filled, and a text has its background in the place of
    /// that; for the others this does nothing.
    func setFilled(_ filled: Bool) {
        changeStyle(
            appliesTo: { $0.canFill || $0.hasBackground }, { $0.isFilled = filled })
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
    /// when some spotlight had another dim; with none on the image, or all of them dimmed so
    /// already, there is none. For anything else this does nothing.
    func setDim(_ dim: SpotlightDim) {
        guard !isBusy, drag == nil, textEditing == nil else { return }
        let kind = selectedAnnotation?.kind ?? tool.kind
        guard kind?.usesDim == true else { return }
        toolStyles[.spotlight, default: AnnotationStyle()].dim = dim
        guard annotations.contains(where: { $0.kind == .spotlight && $0.style.dim != dim }) else {
            return
        }
        record(annotations)
        annotations = annotations.map { annotation in
            guard annotation.kind == .spotlight else { return annotation }
            var changed = annotation
            changed.style.dim = dim
            return changed
        }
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
            record(annotations)
            var changed = selected
            changed.style = style
            // A region whose look the user changed is no longer the automatic mosaic's.
            changed.isAuto = false
            if selected.kind == .text {
                changed = Self.measured(changed).kept(within: imageBounds)
            }
            annotations[index] = changed
        } else if let kind = tool.kind {
            guard appliesTo(kind) else { return }
            change(&toolStyles[kind, default: AnnotationStyle()])
        }
    }

    // MARK: Zoom

    func zoomIn() {
        zoom = zoom.zoomedIn()
    }

    func zoomOut() {
        zoom = zoom.zoomedOut()
    }

    func fitToWindow() {
        zoom = .fit(imageSize: imageSize, viewport: viewport)
    }

    func actualSize() {
        zoom = .actualSize
    }

    /// The click on the percentage: from fit to 100%, from anything else back to fit.
    func toggleFit() {
        zoom = zoom.toggled(imageSize: imageSize, viewport: viewport)
    }

    /// The window changed size: a fit follows it, a scale the user chose stays.
    func viewportChanged(to viewport: CGSize) {
        self.viewport = viewport
        zoom = zoom.viewportChanged(imageSize: imageSize, viewport: viewport)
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
        if drag != nil { cancelDrag() }
        isBusy = true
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

    private var isIdle: Bool { !isBusy && drag == nil && textEditing == nil }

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
