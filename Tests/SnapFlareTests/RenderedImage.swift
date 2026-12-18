import AppKit
import CoreGraphics
import SwiftUI

@testable import SnapFlare

/// The pixels of a rendered view, for tests that look at where things are drawn.
struct RenderedImage {
    struct Pixel {
        let red: UInt8
        let green: UInt8
        let blue: UInt8
        let alpha: UInt8

        /// The components are premultiplied, so a dark thing that is not fully opaque is dark
        /// and nearly opaque too.
        var isDark: Bool { alpha > 150 && red < 110 && green < 110 && blue < 110 }
        var isWhite: Bool { alpha == 255 && red > 240 && green > 240 && blue > 240 }
        var isEmpty: Bool { alpha == 0 }

        /// Whether this is the accent color of the system, as the light appearance has it: what
        /// the selection of an annotation and the line of a crop are drawn in. It is whatever the
        /// machine is set to, so the test is of the color and not of a value that is typed here.
        @MainActor
        func isAccent(within tolerance: Int = 40) -> Bool {
            var accent = (red: 0, green: 122, blue: 255)
            NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
                guard let color = NSColor.controlAccentColor.usingColorSpace(.deviceRGB) else {
                    return
                }
                accent = (
                    Int((color.redComponent * 255).rounded()),
                    Int((color.greenComponent * 255).rounded()),
                    Int((color.blueComponent * 255).rounded())
                )
            }
            return alpha == 255 && abs(Int(red) - accent.red) <= tolerance
                && abs(Int(green) - accent.green) <= tolerance
                && abs(Int(blue) - accent.blue) <= tolerance
        }
    }

    let width: Int
    let height: Int
    private let pixels: [UInt8]

    init(_ image: CGImage) {
        width = image.width
        height = image.height
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let data = context.data!.assumingMemoryBound(to: UInt8.self)
        pixels = Array(UnsafeBufferPointer(start: data, count: width * height * 4))
    }

    /// Renders `view` at one pixel per point, in the light appearance and in English.
    ///
    /// Put something opaque behind a view that is not opaque itself. Where nothing opaque is drawn
    /// the render is not cleared, and it can show what an earlier render of the same size left
    /// there, so a test of "nothing is drawn here" passes or fails by what ran before it.
    @MainActor
    init?(_ view: some View, colorScheme: ColorScheme = .light) {
        let renderer = ImageRenderer(
            content:
                view
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.colorScheme, colorScheme))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        self.init(image)
    }

    /// The color at a pixel, counted from the top left.
    func pixel(column: Int, row: Int) -> Pixel {
        let x = min(max(column, 0), width - 1)
        let y = min(max(row, 0), height - 1)
        let offset = (y * width + x) * 4
        return Pixel(
            red: pixels[offset], green: pixels[offset + 1], blue: pixels[offset + 2],
            alpha: pixels[offset + 3])
    }

    /// The color at `point`, which is in AppKit's geometry: the origin at the bottom left.
    func pixel(at point: CGPoint) -> Pixel {
        pixel(column: Int(point.x), row: height - Int(point.y))
    }

    /// The runs of rows, counted from the top, in which the pixel of `column` satisfies `test`.
    func runs(inColumn column: Int, where test: (Pixel) -> Bool) -> [Range<Int>] {
        runs(count: height) { test(pixel(column: column, row: $0)) }
    }

    /// The runs of columns, counted from the left, in which the pixel of `row` satisfies `test`.
    func runs(inRow row: Int, where test: (Pixel) -> Bool) -> [Range<Int>] {
        runs(count: width) { test(pixel(column: $0, row: row)) }
    }

    /// How many pixels inside `frame`, which is in AppKit's geometry, differ from the same pixels
    /// of `other`, which must be as large as this image. Two renderings of the same view are not
    /// always identical down to the last bit, so a pixel counts only when a color component is
    /// off by more than `tolerance`.
    func differences(from other: RenderedImage, in frame: CGRect, tolerance: Int = 40) -> Int {
        var count = 0
        let rows =
            max(
                0, height - Int(frame.maxY.rounded(.up)))..<min(
                height, height - Int(frame.minY.rounded(.down)))
        let columns =
            max(0, Int(frame.minX.rounded(.down)))..<min(width, Int(frame.maxX.rounded(.up)))
        for row in rows {
            for column in columns {
                let mine = pixel(column: column, row: row)
                let theirs = other.pixel(column: column, row: row)
                let off = [
                    Int(mine.red) - Int(theirs.red), Int(mine.green) - Int(theirs.green),
                    Int(mine.blue) - Int(theirs.blue), Int(mine.alpha) - Int(theirs.alpha),
                ]
                if off.contains(where: { abs($0) > tolerance }) {
                    count += 1
                }
            }
        }
        return count
    }

    /// The runs of columns inside `frame`, which is in AppKit's geometry, in which at least one
    /// pixel differs from the same pixel of `other` by more than `tolerance`, as `differences`
    /// counts them. Runs that are less than `gap` columns apart are one: the letters of a word
    /// leave columns between them in which nothing changes.
    func changedRuns(
        from other: RenderedImage, in frame: CGRect, tolerance: Int = 40, joiningWithin gap: Int = 6
    ) -> [Range<Int>] {
        let rows =
            max(
                0, height - Int(frame.maxY.rounded(.up)))..<min(
                height, height - Int(frame.minY.rounded(.down)))
        let columns =
            max(0, Int(frame.minX.rounded(.down)))..<min(width, Int(frame.maxX.rounded(.up)))
        let changed = runs(count: width) { column in
            guard columns.contains(column) else { return false }
            return rows.contains { row in
                let mine = pixel(column: column, row: row)
                let theirs = other.pixel(column: column, row: row)
                return [
                    Int(mine.red) - Int(theirs.red), Int(mine.green) - Int(theirs.green),
                    Int(mine.blue) - Int(theirs.blue), Int(mine.alpha) - Int(theirs.alpha),
                ].contains { abs($0) > tolerance }
            }
        }
        var joined: [Range<Int>] = []
        for run in changed {
            if let last = joined.last, run.lowerBound - last.upperBound < gap {
                joined[joined.count - 1] = last.lowerBound..<run.upperBound
            } else {
                joined.append(run)
            }
        }
        return joined
    }

    private func runs(count: Int, where test: (Int) -> Bool) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var start: Int?
        for index in 0..<count {
            if test(index) {
                if start == nil { start = index }
            } else if let begun = start {
                runs.append(begun..<index)
                start = nil
            }
        }
        if let begun = start { runs.append(begun..<count) }
        return runs
    }
}
