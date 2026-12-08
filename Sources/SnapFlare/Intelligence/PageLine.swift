import CoreGraphics

/// A line as the layout sees it: what it says, and where it is in the points of the whole picture
/// (F-103).
///
/// Made once from each line that a recognizer read. It holds no object of the recognizer, so it can
/// be passed around and tested with plain values.
struct PageLine: Equatable, Sendable {
    let text: String
    /// Empty when the recognizer could not say where the line is: such a line is neither a key nor
    /// a value, because nothing can be said of what is beside it or under it.
    let rect: CGRect

    var hasPlace: Bool { !rect.isEmpty }

    init(text: String, rect: CGRect) {
        self.text = text
        self.rect = rect
    }

    /// - Parameter frame: Where the picture the line was read in is, in the points of the whole
    ///   picture: a band of a tall picture is the part of it that it is.
    init(_ line: any RecognizedLine, frame: CGRect) {
        self.init(text: line.text, rect: DetectionGeometry.points(of: line.box, in: frame))
    }
}
