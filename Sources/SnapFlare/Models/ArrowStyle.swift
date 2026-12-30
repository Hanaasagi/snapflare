/// How an arrow is drawn (M11.12, F-005): the shaft and the head that belong together. Only an
/// arrow has one; a line is a line whatever this says.
enum ArrowStyle: String, Sendable, CaseIterable {
    /// A line of even width with a solid triangle at its tip: what an arrow has always been, and
    /// what a new one is.
    case stroked
    /// A band that grows from a thin tail to a wide neck, and a head whose back is cut in towards
    /// the tip. It is filled, not stroked.
    case tapered
}
