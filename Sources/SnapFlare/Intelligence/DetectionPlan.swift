/// How a picture is read: in what pieces, and in how many passes over it (F-103).
///
/// The system's recognizer does not read every picture the same way: what it reads of a page
/// changes with how the page is cut, and a picture that is very tall is read badly, or not at all,
/// in one piece, without an error. So the picture is read in bands, and maybe also as a whole, and
/// what is found in any of the passes counts.
struct DetectionPlan: Equatable, Sendable {
    enum Pass: Equatable, Sendable {
        /// The picture in one piece.
        case whole
        /// Bands of at most `height` rows, from the top, each one overlapping the one before by
        /// `overlap` rows so that a line cut by the edge of a band is whole in the next.
        case bands(height: Int, overlap: Int)
    }

    var passes: [Pass]
    /// The picture is not read in one piece when it has more rows than this.
    var wholeLimit: Int

    /// What read best on the evaluation set of M6.1: the whole picture when it is not tall, and
    /// bands of 1,200 rows. One piece is not read reliably above 4,000 rows (every value was found
    /// at 4,000 rows, 55% at 6,000 and none at 28,000), and reading several pieces at the same time
    /// is not faster than one after the other.
    static let standard = DetectionPlan(
        passes: [.whole, .bands(height: 1_200, overlap: 120)], wholeLimit: 4_000)

    /// The pieces to read, as the rows of the picture each one holds, pass after pass and from the
    /// top down in a pass. A piece that an earlier pass read already is not read twice.
    func slices(imageHeight: Int) -> [Range<Int>] {
        guard imageHeight > 0 else { return [] }
        var slices: [Range<Int>] = []
        for pass in passes {
            switch pass {
            case .whole:
                if imageHeight <= wholeLimit { slices.append(0..<imageHeight) }
            case .bands(let height, let overlap):
                slices += Self.bands(height: height, overlap: overlap, imageHeight: imageHeight)
            }
        }
        var seen: Set<Range<Int>> = []
        return slices.filter { seen.insert($0).inserted }
    }

    /// Bands of at most `height` rows that cover `0..<imageHeight`, each one starting `overlap`
    /// rows above the end of the one before (at most half a band, so that every step goes on).
    static func bands(height: Int, overlap: Int, imageHeight: Int) -> [Range<Int>] {
        guard height > 0, imageHeight > 0 else { return [] }
        let step = height - min(max(0, overlap), height / 2)
        var bands: [Range<Int>] = []
        var start = 0
        while true {
            let end = min(start + height, imageHeight)
            bands.append(start..<end)
            if end == imageHeight { break }
            start += step
        }
        return bands
    }
}
