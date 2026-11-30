import CoreGraphics

@testable import SnapFlare

extension CGRect {
    /// Whether every edge is within `tolerance` of the same edge of `other`.
    func isClose(to other: CGRect, tolerance: CGFloat = 1e-6) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}

/// A line of text that a recognizer read, with every character as wide as any other, so that
/// where a range of it is can be worked out without a recognizer.
struct UniformLine: RecognizedLine {
    let text: String
    let box: CGRect

    func box(of range: Range<String.Index>) -> CGRect? {
        let count = CGFloat(text.count)
        let before = CGFloat(text.distance(from: text.startIndex, to: range.lowerBound))
        let length = CGFloat(text.distance(from: range.lowerBound, to: range.upperBound))
        return CGRect(
            x: box.minX + box.width * before / count, y: box.minY,
            width: box.width * length / count,
            height: box.height)
    }
}

/// A line that says where any part of it is with one rectangle that it is given, or cannot say.
struct FixedLine: RecognizedLine {
    let text: String
    let box: CGRect
    var exact: CGRect?

    func box(of range: Range<String.Index>) -> CGRect? { exact }
}
