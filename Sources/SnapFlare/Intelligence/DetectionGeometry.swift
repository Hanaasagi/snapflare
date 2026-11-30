import CoreGraphics

/// The geometry of turning what a recognizer saw into regions (F-103). Pure functions of
/// rectangles, in points from the top left corner of the picture unless it says otherwise.
enum DetectionGeometry {
    /// How far a region reaches past the characters it covers, in points: the edge of a character
    /// is soft, and a mosaic that stopped at it would leave a thin line of pixels readable. A
    /// starting value, to be looked at on real pictures.
    static let outset: CGFloat = 2

    /// A place given as fractions of the width and height of a picture, from its top left corner,
    /// in points, given where that picture is (`frame`, in points).
    static func points(of fractions: CGRect, in frame: CGRect) -> CGRect {
        CGRect(
            x: frame.minX + fractions.minX * frame.width,
            y: frame.minY + fractions.minY * frame.height,
            width: fractions.width * frame.width, height: fractions.height * frame.height)
    }

    /// `rect` with `outset` more on every side, cut down to `bounds`; nil when nothing of it is
    /// inside `bounds`, so that there is no region to put.
    static func grown(_ rect: CGRect, within bounds: CGRect) -> CGRect? {
        let grown = rect.insetBy(dx: -outset, dy: -outset).intersection(bounds)
        return grown.isNull || grown.isEmpty ? nil : grown
    }

    /// The regions of one line, where the ones that touch are made one: two numbers with a comma
    /// between them are one mosaic, not two with a hairline gap.
    static func merged(_ regions: [SensitiveRegion]) -> [SensitiveRegion] {
        combine(regions) { $0.intersects($1) }
    }

    /// The regions that were found by reading the same text more than once (neighbouring bands
    /// overlap, and there are more passes over the picture than one), made one each: those that
    /// cover most of the smaller one of the two are the same place. The result is from the top
    /// down and then from the left.
    static func consolidated(_ regions: [SensitiveRegion]) -> [SensitiveRegion] {
        combine(regions, when: overlapsMostly).sorted {
            ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX)
        }
    }

    /// Whether the area two rectangles share is at least half of the smaller one's.
    static func overlapsMostly(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = a.intersection(b)
        guard !shared.isNull, !shared.isEmpty else { return false }
        let smaller = min(a.width * a.height, b.width * b.height)
        return smaller > 0 && shared.width * shared.height >= smaller / 2
    }

    /// Makes one region of any two that `related` says belong together, again and again until
    /// no two do. The rectangle is the union of theirs, the categories are both.
    private static func combine(
        _ regions: [SensitiveRegion], when related: (CGRect, CGRect) -> Bool
    ) -> [SensitiveRegion] {
        var items = regions
        var changed = true
        while changed {
            changed = false
            search: for first in items.indices {
                for second in items.indices where second > first {
                    guard related(items[first].rect, items[second].rect) else { continue }
                    items[first] = SensitiveRegion(
                        rect: items[first].rect.union(items[second].rect),
                        categories: items[first].categories.union(items[second].categories))
                    items.remove(at: second)
                    changed = true
                    break search
                }
            }
        }
        return items
    }
}
