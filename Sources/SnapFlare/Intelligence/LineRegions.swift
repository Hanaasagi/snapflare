import CoreGraphics
import Foundation

/// From the lines a recognizer read to the regions that hold sensitive text (F-103).
enum LineRegions {
    /// The regions for what the rules find in `lines`, and for the values that the labels in
    /// them say are sensitive.
    ///
    /// A region is where the recognizer says the characters of the match are, or the whole line
    /// when it cannot say: covering too much is better than leaving a number readable. The
    /// words in front of a value stay as they were. A value in a line of its own, beside its
    /// label in another, is the whole line (`LabeledValues`).
    ///
    /// - Parameters:
    ///   - frame: Where the picture the lines were read in is, in the points of the whole
    ///     picture. A band of a tall picture is the part of it that it is.
    ///   - bounds: The whole picture in points; regions are cut down to it.
    ///   - now: What day it is, for the birth date inside an ID number.
    static func regions(
        in lines: [any RecognizedLine], frame: CGRect, bounds: CGRect, now: Date = .now
    ) -> [SensitiveRegion] {
        let ofTheText = lines.flatMap { line -> [SensitiveRegion] in
            let found = SensitiveRules.matches(in: line.text, now: now).compactMap { match in
                region(of: match, in: line, frame: frame, bounds: bounds)
            }
            return DetectionGeometry.merged(found)
        }
        return ofTheText + LabeledValues.regions(in: lines, frame: frame, bounds: bounds)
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
