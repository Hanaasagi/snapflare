import CoreGraphics

/// Which of the rectangles the automatic mosaic found are worth a region (F-103).
///
/// A picture that was given a mosaic by hand over a phone number does not need a second one over
/// the same number when the automatic mosaic finds it, and neither does a region that the user
/// has moved a little when the automatic mosaic runs again. A rectangle that mosaics and regions
/// cover already, by 80 per cent of its area or more, is left out.
///
/// The share is measured, not computed: a grid of points over the rectangle is asked whether the
/// mosaics cover each point, so a stroke with its round ends and its brush counts as exactly
/// what it paints. That is right to within a few per cent, which is as close as "most of it" needs.
enum RegionCoverage {
    /// From this share of its area on a rectangle is covered, and left out.
    static let threshold: CGFloat = 0.8

    /// The distance between the points of the grid, in image points, and the most of them across
    /// and down. A line of text is one or two dozen points high, so a few of them fall on it; a
    /// whole page is as wide as the image, and the grid does not grow with it.
    private static let step: CGFloat = 3
    private static let mostColumns = 40
    private static let mostRows = 12

    /// The rectangles of `found` that are not covered, in the order they came.
    ///
    /// What covers is the mosaics of `annotations` and its regions, whoever made them, and the
    /// rectangles of `found` that are kept, as the regions they will be: of two rectangles that
    /// are on top of each other only the first is kept. A rectangle with no area is dropped.
    static func uncovered(_ found: [CGRect], by annotations: [Annotation]) -> [CGRect] {
        let coverings = annotations.filter { $0.kind == .mosaic || $0.kind == .region }
        var kept: [CGRect] = []
        for rect in found where !rect.isEmpty {
            if share(of: rect, coveredBy: coverings, and: kept) < threshold { kept.append(rect) }
        }
        return kept
    }

    /// The share of `rect` under `coverings` and `rectangles`, from 0 to 1.
    private static func share(
        of rect: CGRect, coveredBy coverings: [Annotation], and rectangles: [CGRect]
    ) -> CGFloat {
        // What is nowhere near the rectangle does not have to be asked about each point.
        let near = coverings.filter { $0.paintedBounds.intersects(rect) }
        let nearRectangles = rectangles.filter { $0.intersects(rect) }
        guard !near.isEmpty || !nearRectangles.isEmpty else { return 0 }

        let columns = min(mostColumns, max(1, Int((rect.width / step).rounded(.up))))
        let rows = min(mostRows, max(1, Int((rect.height / step).rounded(.up))))
        var covered = 0
        for row in 0..<rows {
            for column in 0..<columns {
                let point = CGPoint(
                    x: rect.minX + (CGFloat(column) + 0.5) * rect.width / CGFloat(columns),
                    y: rect.minY + (CGFloat(row) + 0.5) * rect.height / CGFloat(rows))
                if nearRectangles.contains(where: { $0.contains(point) })
                    || near.contains(where: { $0.distance(to: point) <= 0 })
                {
                    covered += 1
                }
            }
        }
        return CGFloat(covered) / CGFloat(columns * rows)
    }
}
