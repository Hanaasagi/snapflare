import CoreGraphics

/// A place in a picture where there is sensitive text (F-103): a rectangle in the points of the
/// picture, from its top left corner, which is how the annotations of the editor are placed.
struct SensitiveRegion: Equatable, Sendable {
    var rect: CGRect
    /// What kinds of text it covers: more than one when regions that touched were made one.
    var categories: Set<SensitiveCategory>
}
