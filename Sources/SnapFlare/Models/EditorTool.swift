import Foundation

/// Which tool the next drag on the canvas uses. The raw value is the name the catalog uses:
/// `editor.tool.<raw value>`, and the name the tool that the user chose last is remembered under
/// (`EditorStyleMemory`).
enum EditorTool: String, Sendable, CaseIterable {
    case select
    case arrow
    case line
    case rectangle
    case ellipse
    case pen
    /// A band of ink along a line of writing (M12.7, F-005): a drag paints it, ⇧ makes it
    /// straight, and its width is a size in points on the card.
    case highlight
    case spotlight
    case text
    /// A numbered step marker (M12.3, F-005): a press puts one down, a drag pulls an arrow out
    /// of it. The digit counts up from the markers already on the picture.
    case step
    case mosaic
    /// The one global text watermark (M11.9, F-023). It draws nothing on the canvas: its card
    /// sets the words, the color and the opacity, and the renderer tiles them over the picture.
    case watermark
    /// Cuts the picture to a rectangle that a drag chooses (M10.2). It draws nothing.
    case crop

    /// What the tool draws; nil for the one that selects and the one that crops.
    var kind: AnnotationKind? {
        switch self {
        case .select, .crop, .watermark: nil
        case .arrow: .arrow
        case .line: .line
        case .rectangle: .rectangle
        case .ellipse: .ellipse
        case .pen: .pen
        case .highlight: .highlight
        case .spotlight: .spotlight
        case .text: .text
        case .step: .step
        case .mosaic: .mosaic
        }
    }
}
