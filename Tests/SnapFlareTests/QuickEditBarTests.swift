import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The bar of the editing of a selection in place (M10.5, F-014), drawn in no window: that the ✕
/// and the ✓ at its end are buttons like the tools, with the same room above and below, and with
/// nothing behind them or round them that the tools do not have. How the bar looks as a whole is
/// for its Previews and the L3 steps of F-014.
@MainActor
@Suite("QuickEditBar")
struct QuickEditBarTests {
    private func bar() -> QuickEditBar {
        QuickEditBar(state: PreviewEditor.state(), onCancel: {}, onConfirm: {})
    }

    private func rendered(_ scheme: ColorScheme) throws -> RenderedImage {
        try #require(RenderedImage(bar(), colorScheme: scheme))
    }

    /// Whether two pixels are of one color: two renderings are not always the same to the last
    /// bit, and the edge of a line is soft.
    private func same(_ first: RenderedImage.Pixel, _ second: RenderedImage.Pixel) -> Bool {
        abs(Int(first.red) - Int(second.red)) <= 2 && abs(Int(first.green) - Int(second.green)) <= 2
            && abs(Int(first.blue) - Int(second.blue)) <= 2
            && abs(Int(first.alpha) - Int(second.alpha)) <= 2
    }

    /// The columns of the left edge of the cell of each of the two buttons at the end, from the
    /// right edge of the bar: 8 points of padding, the ✓ of 28, a gap of 4, the ✕ of 28.
    private func cells(of image: RenderedImage) -> [Int] {
        [image.width - 8 - 28 - 4 - 28, image.width - 8 - 28]
    }

    @Test("the bar is 40 points high, with the two buttons at its end as high as the tools: 24")
    func height() {
        let fitting = NSHostingView(
            rootView: bar().environment(\.locale, Locale(identifier: "en"))
        ).fittingSize

        #expect(fitting.height == 40)
    }

    @Test("above and below the ✕ and the ✓ nothing is drawn, as above and below the tools")
    func nothingAboveOrBelowTheEnds() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            // The fill of the bar, away from every picture.
            let fill = image.pixel(column: image.width / 2, row: 4)
            let ends = (image.width - 68)..<(image.width - 8)

            // The buttons are in rows 8 to 31 of the 40; the line round the bar is at row 0 and 39.
            for row in [3, 4, 5, 6, 33, 34, 35, 36] {
                for column in ends {
                    #expect(
                        same(image.pixel(column: column, row: row), fill),
                        "\(scheme) at row \(row), column \(column)")
                }
            }
        }
    }

    @Test("behind the ✕ and the ✓ at rest there is no fill and no frame: only the picture")
    func nothingBehindTheEnds() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            for left in cells(of: image) {
                // The edges of the cell of the button, inside its rounded corners.
                for (column, row) in [(1, 12), (1, 20), (1, 28), (26, 12), (26, 20), (26, 28)] {
                    #expect(
                        same(image.pixel(column: left + column, row: row), fill),
                        "\(scheme), cell at \(left), column \(column), row \(row)")
                }
            }
        }
    }

    @Test("the ✓ has its picture in another color than the ✕: the accent color, with no fill")
    func confirmIsInTheAccentColor() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            /// The color in the cell that is farthest from the fill: the middle of a line.
            func strongest(_ left: Int) -> RenderedImage.Pixel {
                var found = fill
                var farthest = -1
                for row in 8..<32 {
                    for column in left..<(left + 28) {
                        let pixel = image.pixel(column: column, row: row)
                        let distance =
                            abs(Int(pixel.red) - Int(fill.red))
                            + abs(Int(pixel.green) - Int(fill.green))
                            + abs(Int(pixel.blue) - Int(fill.blue))
                        if distance > farthest {
                            found = pixel
                            farthest = distance
                        }
                    }
                }
                return found
            }
            let lefts = cells(of: image)
            let cancel = strongest(lefts[0])
            let confirm = strongest(lefts[1])

            let apart =
                abs(Int(cancel.red) - Int(confirm.red))
                + abs(Int(cancel.green) - Int(confirm.green))
                + abs(Int(cancel.blue) - Int(confirm.blue))
            #expect(apart > 60, "\(scheme): \(cancel) and \(confirm)")
        }
    }

    @Test(
        "the ✕ and the ✓ are pictures of 18 points in the middle of their cells, as the tools are")
    func picturesInTheMiddle() throws {
        for scheme in [ColorScheme.light, .dark] {
            let image = try rendered(scheme)
            let fill = image.pixel(column: image.width / 2, row: 4)

            for left in cells(of: image) {
                var inside = 0
                var outside: [String] = []
                for row in 8..<32 {
                    for column in left..<(left + 28)
                    where !same(image.pixel(column: column, row: row), fill) {
                        // 18 points in 28 by 24 leave 5 on each side, and 3 above and below.
                        if (left + 4)...(left + 23) ~= column && 10...29 ~= row {
                            inside += 1
                        } else {
                            outside.append("\(column - left),\(row)")
                        }
                    }
                }
                #expect(inside > 12, "\(scheme), cell at \(left) has no picture")
                #expect(outside.isEmpty, "\(scheme), cell at \(left) draws \(outside)")
            }
        }
    }
}
