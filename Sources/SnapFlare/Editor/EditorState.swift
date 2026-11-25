import Combine
import CoreGraphics

/// Which tool the next drag on the canvas uses. The raw value is the name the catalog uses:
/// `editor.tool.<raw value>`.
enum EditorTool: String, Sendable, CaseIterable {
    case select
    case arrow
    case rectangle
    case ellipse
    case pen
    case mosaic

    /// What the tool draws; nil for the one that selects.
    var kind: AnnotationKind? {
        switch self {
        case .select: nil
        case .arrow: .arrow
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .pen: .pen
        case .mosaic: .mosaic
        }
    }
}

/// What the attribute bar shows.
enum EditorAttributes: Equatable, Sendable {
    /// Nothing to set: the selection tool with nothing selected. The bar shows a line of help.
    case hint
    /// The look of what is selected, or of what the tool draws next. What of the style there is to
    /// set depends on the kind: `AnnotationKind.usesColor`, `canFill` and `usesEffect`.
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
    /// What the drag in progress would make, drawn while the mouse is still down.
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
    var hasAnnotations: Bool { !annotations.isEmpty }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var attributes: EditorAttributes {
        if let selected = selectedAnnotation {
            return .controls(kind: selected.kind, style: selected.style)
        }
        if let kind = tool.kind {
            return .controls(kind: kind, style: toolStyle(of: kind))
        }
        return .hint
    }

    /// The look the tool of `kind` draws with next.
    func toolStyle(of kind: AnnotationKind) -> AnnotationStyle {
        toolStyles[kind] ?? AnnotationStyle()
    }

    // MARK: Tools

    /// Another tool takes the selection off. The same tool again changes nothing.
    func selectTool(_ tool: EditorTool) {
        guard !isBusy, drag == nil, tool != self.tool else { return }
        self.tool = tool
        selection = nil
    }

    // MARK: The mouse

    func pointerDown(at point: CGPoint) {
        guard !isBusy, drag == nil else { return }
        beforeDrag = annotations
        let scale = zoom.scale

        // The handles of what is selected come first, with whatever tool.
        if let selected = selectedAnnotation,
            let handle = selected.handle(at: point, radius: Self.handleReach / scale)
        {
            drag = .resizing(original: selected, handle: handle)
            return
        }

        if let kind = tool.kind {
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
            selection = hit.id
            drag = .moving(original: hit, from: point)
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
    }

    /// Esc: puts the drag in progress back as it was, or else takes the selection off.
    func escape() {
        guard !isBusy else { return }
        if drag != nil {
            cancelDrag()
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

    // MARK: History

    func undo() {
        guard !isBusy, drag == nil, let previous = undoStack.popLast() else { return }
        redoStack.append(annotations)
        annotations = previous
        dropSelectionIfGone()
    }

    func redo() {
        guard !isBusy, drag == nil, let next = redoStack.popLast() else { return }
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
        guard !isBusy, drag == nil, let selected = selectedAnnotation else { return }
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
        guard !isBusy, drag == nil, let selected = selectedAnnotation else { return }
        copied = Copied(annotation: selected)
    }

    /// Adds a copy of what was copied, one more step towards the bottom right than the paste
    /// before, as far as the image allows, and selects it. One step of the history.
    ///
    /// The select tool comes on with it: a pasted copy is there to be put in its place, and with
    /// a drawing tool on, a drag on it would draw another annotation instead of moving it. The
    /// tool is not a step of the history, so undoing the paste does not bring the old tool back.
    func paste() {
        guard !isBusy, drag == nil, var copy = copied else { return }
        copy.pasted += 1
        copied = copy
        let offset = Self.pasteOffset * CGFloat(copy.pasted)
        let shifted = copy.annotation.moved(
            by: CGSize(width: offset, height: offset), within: imageBounds)
        let pasted = shifted.with(id: nextID)
        record(annotations)
        annotations.append(pasted)
        nextID += 1
        selection = pasted.id
        tool = .select
    }

    // MARK: Attributes

    /// Not for a mosaic, which has no color.
    func setColor(_ color: AnnotationColor) {
        changeStyle(appliesTo: \.usesColor) { $0.color = color }
    }

    /// The width of a line, or the brush of a mosaic.
    func setWidth(_ width: AnnotationWidth) {
        changeStyle { $0.width = width }
    }

    /// Only a rectangle or an ellipse can be filled; for the others this does nothing.
    func setFilled(_ filled: Bool) {
        changeStyle(appliesTo: \.canFill) { $0.isFilled = filled }
    }

    /// Only a mosaic has an effect; for the others this does nothing.
    func setEffect(_ effect: MosaicEffect) {
        changeStyle(appliesTo: \.usesEffect) { $0.effect = effect }
    }

    /// Only a mosaic has a strength; for the others this does nothing.
    func setStrength(_ strength: MosaicStrength) {
        changeStyle(appliesTo: \.usesEffect) { $0.strength = strength }
    }

    /// Changes the selected annotation, which can be undone. What changed, and only that, is also
    /// what the next annotation of this kind starts with. With nothing selected it is the
    /// drawing tool that gets the change.
    ///
    /// - Parameter appliesTo: Which kinds the change is for; for the others it does nothing, and
    ///   leaves no step in the history. By default it is for all of them.
    private func changeStyle(
        appliesTo: (AnnotationKind) -> Bool = { _ in true },
        _ change: (inout AnnotationStyle) -> Void
    ) {
        guard !isBusy, drag == nil else { return }
        if let selected = selectedAnnotation, let index = annotations.firstIndex(of: selected) {
            guard appliesTo(selected.kind) else { return }
            change(&toolStyles[selected.kind, default: AnnotationStyle()])
            var style = selected.style
            change(&style)
            guard style != selected.style else { return }
            record(annotations)
            annotations[index].style = style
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

    /// Copy or Save starts. A drag in progress is put back first.
    func beginExport() {
        if drag != nil { cancelDrag() }
        isBusy = true
    }

    func endExport() {
        isBusy = false
    }
}
