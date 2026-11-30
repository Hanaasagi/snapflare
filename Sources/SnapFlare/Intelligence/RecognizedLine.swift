import CoreGraphics

/// A line of text that a recognizer read in a picture, and where it is (F-103).
///
/// Places are fractions of the picture's width and height, from its top left corner, so that a
/// line means the same in a picture of any size. The recognizer that makes these (`Vision`) turns
/// its own, which start at the bottom left, before it hands them over.
///
/// Lines are used where they were made and not passed on to other threads: the system's
/// recognizer gives objects that cannot be.
protocol RecognizedLine {
    var text: String { get }
    /// The line as a whole.
    var box: CGRect { get }
    /// Where the characters of `range` are, or nil when the recognizer cannot tell.
    func box(of range: Range<String.Index>) -> CGRect?
}

/// What reads the lines of text in a picture. It may take as long as it needs, so it is called on
/// a thread that is not the main one.
typealias TextRecognition = @Sendable (CGImage) throws -> [any RecognizedLine]
