import CoreGraphics
import Foundation

/// From the lines a recognizer read to the regions that hold sensitive text (F-103).
enum LineRegions {
    /// The regions for what the rules find in `lines`, and for the values that the lines around
    /// them say are sensitive.
    ///
    /// A region is where the recognizer says the characters of the match are, or the whole line
    /// when it cannot say: covering too much is better than leaving a number readable. The
    /// words in front of a value stay as they were. A value in a line of its own, beside or under
    /// its label in another, is the whole line; a value after the colon of its key is the
    /// characters of it (`LabeledValues`). A value that a rule of the text found is one region.
    ///
    /// - Parameters:
    ///   - frame: Where the picture the lines were read in is, in the points of the whole
    ///     picture. A band of a tall picture is the part of it that it is.
    ///   - bounds: The whole picture in points; regions are cut down to it.
    ///   - now: What day it is, for the birth date inside an ID number.
    ///   - names: What tells whether a value that a key has is the name of a person.
    static func regions(
        in lines: [any RecognizedLine], frame: CGRect, bounds: CGRect, now: Date = .now,
        names: any NameRecognizing = NoNames()
    ) -> [SensitiveRegion] {
        let ofTheText = lines.flatMap { line -> [SensitiveRegion] in
            let found = SensitiveRules.matches(in: line.text, now: now).compactMap { match in
                region(of: match, in: line, frame: frame, bounds: bounds)
            }
            return DetectionGeometry.merged(found)
        }
        let ofTheValues = LabeledValues.regions(
            in: lines, frame: frame, bounds: bounds, names: names
        )
        .filter { value in !ofTheText.contains { covers($0, value) } }
        return ofTheText + ofTheValues
    }

    /// Whether a region of the text is already where a value is, and of its kinds: the number
    /// after "手机号：" is found by the rules of the text and by the key before it, and is one.
    private static func covers(_ found: SensitiveRegion, _ value: SensitiveRegion) -> Bool {
        found.rect.insetBy(dx: -1e-6, dy: -1e-6).contains(value.rect)
            && found.categories.isSuperset(of: value.categories)
    }

    private static func region(
        of match: SensitiveMatch, in line: any RecognizedLine, frame: CGRect, bounds: CGRect
    ) -> SensitiveRegion? {
        let exact = line.box(of: match.range).flatMap { $0.isEmpty ? nil : $0 }
        let fractions = exact ?? line.box
        guard !fractions.isEmpty,
            let rect = DetectionGeometry.grown(
                DetectionGeometry.points(of: fractions, in: frame), within: bounds)
        else { return nil }
        return SensitiveRegion(rect: rect, categories: [match.category])
    }
}
