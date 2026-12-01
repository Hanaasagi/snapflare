import CoreGraphics

/// The values that a label in a line of its own says are sensitive (F-103): the number beside
/// "手机号码", the name beside "联系人", the key beside "Secret Key".
///
/// A page that is laid out as a table or a card has its labels in one column and its values in the
/// next, and the recognizer reads each as a line of its own. The rules over the text of a line
/// cannot see the label of a value then; this looks at the places of the lines instead. The value
/// of a label is the nearest line to its right on the same row, and it is covered when it is of
/// the form that the label says (`SensitiveLabels.accepts`). A heading, a tag at the other end of
/// a card, or a line on another row is not a value.
enum LabeledValues {
    /// How far to the right of its label a value may begin, in heights of the label: the columns
    /// of a table are some words apart, and the other end of a card is not.
    static let reach: CGFloat = 20

    /// How far a line may overlap the end of the label and still be to the right of it, in
    /// points: the places of two lines that touch are not exact.
    private static let overlap: CGFloat = 2

    /// The regions of the values that labels in `lines` say are sensitive.
    ///
    /// - Parameters:
    ///   - frame: Where the picture the lines were read in is, in the points of the whole picture.
    ///   - bounds: The whole picture in points; regions are cut down to it.
    static func regions(
        in lines: [any RecognizedLine], frame: CGRect, bounds: CGRect
    ) -> [SensitiveRegion] {
        let places = lines.map { DetectionGeometry.points(of: $0.box, in: frame) }
        var found: [SensitiveRegion] = []
        for (index, line) in lines.enumerated() {
            guard !places[index].isEmpty, let kind = SensitiveLabels.kind(of: line.text),
                let value = valueIndex(of: index, places: places),
                SensitiveLabels.accepts(lines[value].text, as: kind),
                let rect = DetectionGeometry.grown(places[value], within: bounds)
            else { continue }
            found.append(SensitiveRegion(rect: rect, categories: [kind.category]))
        }
        return found
    }

    /// The nearest line to the right of the label on its row, whatever it is.
    private static func valueIndex(of label: Int, places: [CGRect]) -> Int? {
        let place = places[label]
        var nearest: (index: Int, gap: CGFloat)?
        for (index, other) in places.enumerated() where index != label && !other.isEmpty {
            let gap = other.minX - place.maxX
            guard gap >= -overlap, gap <= reach * place.height, isOnTheRow(place, other) else {
                continue
            }
            if gap < nearest?.gap ?? .infinity { nearest = (index, gap) }
        }
        return nearest?.index
    }

    /// Whether two lines share at least half of the height of the smaller one of the two.
    private static func isOnTheRow(_ label: CGRect, _ other: CGRect) -> Bool {
        let shared = min(label.maxY, other.maxY) - max(label.minY, other.minY)
        return shared >= 0.5 * min(label.height, other.height)
    }
}
