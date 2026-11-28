import CoreGraphics

/// A page seen through a window that scrolls, with the things that a real window adds to it and
/// that a stitching of frames has to cope with. The frames are what the screen capture would give.
struct ScrollScene {
    typealias Area = (rows: Range<Int>, columns: Range<Int>)

    let page: ScrollDocument
    /// The number of rows of the window.
    let height: Int
    /// Whether the bars at the top and the bottom of the page stay where they are on the screen,
    /// as a header and a footer do. If not, they scroll with the page like the rest of it.
    var fixedBars = true
    /// A scroll bar that moves with the position, in the right 8 pixels.
    var scrollBar = false
    /// Flat gray at the same place in every frame, like the highlight under the mouse.
    var highlight: Area?
    /// A flat patch at the same place in every frame, like a button that floats over the page.
    var widget: Area?
    /// Noise that is different in every frame, like a video that plays.
    var video: Area?
    /// A part of the window that does not scroll with the page: the left `sideBarColumns` pixels.
    var sideBarColumns = 0
    /// Rows of the page that are blank gray, as an image that is not loaded yet is, until the
    /// frame with the number `paintedFrom`.
    var unpainted: Range<Int>?
    var paintedFrom = 0

    init(page: ScrollDocument, height: Int) {
        self.page = page
        self.height = height
    }

    /// The window at `offset`: its first row shows row `offset` of the page. `number` counts the
    /// frames, for the things that change from frame to frame.
    func frame(at offset: Int, number: Int = 0) -> CGImage {
        let width = page.width
        var rows = (0..<height).map { page.row(offset + $0) }
        if let unpainted, number < paintedFrom {
            for row in 0..<height where unpainted.contains(offset + row) {
                rows[row] = [UInt8](repeating: 200, count: width * 4)
            }
        }
        if fixedBars {
            for row in 0..<page.headerRows { rows[row] = page.row(row) }
            for row in 0..<page.footerRows {
                rows[height - page.footerRows + row] = page.row(page.height - page.footerRows + row)
            }
        }
        if sideBarColumns > 0 {
            for row in 0..<height {
                let fixed = page.row(row)
                for index in 0..<sideBarColumns * 4 { rows[row][index] = fixed[index] }
            }
        }
        if scrollBar {
            let thumb = offset * height / page.height
            for row in thumb..<min(height, thumb + 30) {
                for column in width - 8..<width { fill(&rows[row], column: column, value: 20) }
            }
        }
        for (area, value) in [(highlight, UInt8(90)), (widget, UInt8(120))] {
            guard let area else { continue }
            for row in area.rows {
                for column in area.columns { fill(&rows[row], column: column, value: value) }
            }
        }
        if let video {
            var random = ScrollRandom(seed: UInt64(number) &+ 1_000)
            for row in video.rows {
                for column in video.columns {
                    fill(
                        &rows[row], column: column, value: UInt8.random(in: 0...255, using: &random)
                    )
                }
            }
        }
        return ScrollPicture.image(bytes: rows.flatMap { $0 }, width: width, height: height)
    }

    /// What a perfect stitching of the frames from `firstOffset` to `lastOffset` gives: the page
    /// from the first row of the first frame to the last row of the last, with the bars once.
    func expectedPicture(from firstOffset: Int = 0, through lastOffset: Int) -> [UInt8] {
        let header = fixedBars ? page.headerRows : 0
        let footer = fixedBars ? page.footerRows : 0
        var bytes = fixedBars ? page.bytes(0..<page.headerRows) : []
        bytes += page.bytes(firstOffset + header..<lastOffset + height - footer)
        if fixedBars { bytes += page.bytes(page.height - page.footerRows..<page.height) }
        return bytes
    }

    private func fill(_ row: inout [UInt8], column: Int, value: UInt8) {
        row[column * 4] = value
        row[column * 4 + 1] = value
        row[column * 4 + 2] = value
    }
}
