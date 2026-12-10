import CoreGraphics

/// What of the picture has to be drawn again when the annotation that is being drawn changes
/// (F-005). A drag with a drawing tool changes the picture as often as the mouse reports, and
/// each time only a little of it: a stroke grows at its end, a shape follows the corner. Drawing
/// all of the picture again for that costs more than the change does.
enum AnnotationRedraw {
    /// The part of the picture, in image points, that differs when the draft goes from `old` to
    /// `new`; either is nil when there is no draft. Every pixel outside it stays as it is. It
    /// does not include the soft edge of a line, which is a pixel or two outside the geometry:
    /// that is for whoever knows what a pixel is. `.null` when nothing differs.
    ///
    /// A spotlight that begins or ends is different: it is the dim over all of the picture that
    /// comes or goes, so all of the picture differs, and that is `.infinite`. While it is dragged
    /// the dim changes only in the old box and the new one.
    static func region(from old: Annotation?, to new: Annotation?) -> CGRect {
        guard let old else {
            guard let new else { return .null }
            return new.kind == .spotlight ? .infinite : new.paintedBounds
        }
        guard let new else { return old.kind == .spotlight ? .infinite : old.paintedBounds }
        if old == new { return .null }
        return tail(of: old, grownTo: new) ?? old.paintedBounds.union(new.paintedBounds)
    }

    /// The part of a stroke that differs once it has gone on from where it was, or nil when `new`
    /// is not `old` with points added at its end.
    ///
    /// The line runs through the middle of each two points that are next to each other, so what
    /// there already is stays the same up to the middle of the last two points of the old stroke.
    /// What differs is within the box round those two points and the new ones, with half the
    /// width of the line to each side.
    private static func tail(of old: Annotation, grownTo new: Annotation) -> CGRect? {
        guard old.kind.isStroke, new.kind == old.kind, new.id == old.id, new.style == old.style,
            new.points.count > old.points.count, new.points.starts(with: old.points)
        else { return nil }

        var box = CGRect.null
        for point in new.points[max(0, old.points.count - 2)...] {
            box = box.union(CGRect(origin: point, size: .zero))
        }
        let half = new.lineWidth / 2
        return box.insetBy(dx: -half, dy: -half)
    }
}
