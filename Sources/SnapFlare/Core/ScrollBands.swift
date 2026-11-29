/// The rows of two frames that did not move: a bar that stays at the top of the window while the
/// page scrolls below it, and a bar that stays at the bottom.
///
/// Rows that are the same in both frames cannot say how far the page moved, so the search for the
/// distance ignores them. Rows next to a bar that are plain in both frames (a white margin, say)
/// count as a part of the bar. That costs nothing: they carry no detail to search with.
struct ScrollBands: Equatable, Sendable {
    /// The number of rows from the top of the frame that are the same in both frames.
    let top: Int
    /// The number of rows from the bottom of the frame that are the same in both frames.
    let bottom: Int

    static let none = ScrollBands(top: 0, bottom: 0)

    /// The bands of the same two frames seen upside down: the bar at the top is the one at the
    /// bottom.
    var mirrored: ScrollBands { ScrollBands(top: bottom, bottom: top) }

    /// How much two rows may differ, as a mean over their pixels, and still be the same: the
    /// frames are scaled and compressed, so a row that did not move is not always the same to
    /// the last digit.
    static let tolerance = 1.5

    /// The bands of two frames of the same size, whose rows are compared one by one. Frames that
    /// differ in size or not at all have none. Neither have frames that are the same in more than
    /// half of their rows: bars are not that large, and a page that did not move is.
    static func between(_ first: ScrollProbe, _ second: ScrollProbe) -> ScrollBands {
        guard first.width == second.width, first.height == second.height else { return .none }
        let width = first.width
        let height = first.height
        let allowed = Int(tolerance * Double(width))
        return first.pixels.withUnsafeBufferPointer { a in
            second.pixels.withUnsafeBufferPointer { b in
                func same(_ row: Int) -> Bool {
                    var difference = 0
                    for index in row * width..<(row + 1) * width {
                        difference += abs(Int(a[index]) - Int(b[index]))
                    }
                    return difference <= allowed
                }
                var top = 0
                while top < height, same(top) { top += 1 }
                var bottom = 0
                while bottom < height - top, same(height - 1 - bottom) { bottom += 1 }
                if (top + bottom) * 2 > height { return .none }
                return ScrollBands(top: top, bottom: bottom)
            }
        }
    }
}
