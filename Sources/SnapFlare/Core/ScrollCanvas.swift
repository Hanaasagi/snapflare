import CoreGraphics

/// The picture of a scrolling capture while it is put together: a tall bitmap that rows are
/// written to, also again where they were written before.
///
/// The bitmap is kept in chunks of the same height that are made when they are first written to,
/// so that a long capture does not need one huge block of memory, or a copy of everything every
/// time that a part is added. At the end the chunks are drawn into the one picture and let go of
/// as they are drawn, so that the finished picture and the chunks are not in memory twice.
///
/// A picture that grows upwards is built upside down: it is written starting at the bottom of the
/// page, so that the rows are counted the way the picture grows, and it is turned the right way up
/// when it is finished. Turning the rows round does not touch the pixels of a row.
final class ScrollCanvas {
    let width: Int
    let chunkHeight: Int
    /// The color space of the bitmap, that of the frames that are written to it, so that their
    /// colors do not change.
    let colorSpace: CGColorSpace
    private var chunks: [Int: CGContext] = [:]

    /// How many rows the canvas has memory for: the chunks that were written to, whole.
    var heldRows: Int { chunks.count * chunkHeight }

    private static let bitmapInfo =
        CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    /// A canvas of `width` pixels. It draws in `colorSpace`, or in sRGB if that is nil or not one
    /// that a bitmap of 8 bits can be in.
    init?(width: Int, chunkHeight: Int = 1_024, colorSpace: CGColorSpace?) {
        guard width > 0, chunkHeight > 0 else { return nil }
        self.width = width
        self.chunkHeight = chunkHeight
        if let colorSpace, colorSpace.model == .rgb {
            self.colorSpace = colorSpace
        } else if let sRGB = CGColorSpace(name: CGColorSpace.sRGB) {
            self.colorSpace = sRGB
        } else {
            return nil
        }
    }

    /// Writes `rows` of `image`, which is as wide as the canvas, from row `row` of the canvas on.
    /// What was there is replaced, not mixed with the new rows. With `upsideDown` the last of the
    /// rows comes first: the first row of the canvas that is written to is the last of `rows`.
    func write(_ image: CGImage, rows: Range<Int>, to row: Int, upsideDown: Bool = false) {
        precondition(image.width == width, "A canvas is written to with pictures of its width")
        precondition(rows.lowerBound >= 0 && rows.upperBound <= image.height)
        var done = 0
        while done < rows.count {
            let target = row + done
            let inChunk = target % chunkHeight
            let count = min(rows.count - done, chunkHeight - inChunk)
            // The rows of the image that go to this part of the canvas: from the start of `rows`,
            // or from its end if they are turned round.
            let first = upsideDown ? rows.upperBound - done - count : rows.lowerBound + done
            guard
                let chunk = chunk(target / chunkHeight),
                let part = image.cropping(
                    to: CGRect(x: 0, y: first, width: width, height: count))
            else { return }
            // Coordinates of a context start at the bottom, rows are counted from the top.
            draw(
                part,
                in: CGRect(x: 0, y: chunkHeight - inChunk - count, width: width, height: count),
                upsideDown: upsideDown, to: chunk)
            done += count
        }
    }

    /// A picture of its own made of `rows` of `image`, for rows that are needed after the picture
    /// they are in has been let go of.
    func copy(_ rows: Range<Int>, of image: CGImage) -> CGImage? {
        guard !rows.isEmpty, image.width == width, rows.upperBound <= image.height,
            let context = makeContext(height: rows.count),
            let part = image.cropping(
                to: CGRect(x: 0, y: rows.lowerBound, width: width, height: rows.count))
        else { return nil }
        context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: rows.count))
        return context.makeImage()
    }

    /// The picture of the first `height` rows, with `footer` below them. The canvas is empty
    /// afterwards, and a new picture can be started on it. With `upsideDown` the rows were written
    /// upside down: the picture has them turned round, the last of them first, and the footer,
    /// which is given the way it is to be seen, above them.
    func finishImage(height: Int, footer: CGImage?, upsideDown: Bool = false) -> CGImage? {
        let footerRows = footer?.height ?? 0
        let total = height + footerRows
        guard height > 0, let output = makeContext(height: total) else { return nil }
        var start = 0
        while start < height {
            let count = min(chunkHeight, height - start)
            if let chunk = chunks[start / chunkHeight],
                let snapshot = chunk.makeImage(),
                let part = snapshot.cropping(
                    to: CGRect(x: 0, y: 0, width: width, height: count))
            {
                // The first rows are at the top of the picture, at the bottom if it is turned.
                let y = upsideDown ? start : total - start - count
                draw(
                    part, in: CGRect(x: 0, y: y, width: width, height: count),
                    upsideDown: upsideDown, to: output)
            }
            chunks[start / chunkHeight] = nil
            start += count
        }
        chunks.removeAll()
        if let footer {
            let y = upsideDown ? total - footerRows : 0
            output.draw(footer, in: CGRect(x: 0, y: y, width: width, height: footerRows))
        }
        return output.makeImage()
    }

    /// Draws `part` into `rect` of `context`, with its rows turned round if `upsideDown`: mirrored
    /// about the middle of `rect`, which is on a whole pixel, so that nothing is smoothed.
    private func draw(
        _ part: CGImage, in rect: CGRect, upsideDown: Bool, to context: CGContext
    ) {
        guard upsideDown else {
            context.draw(part, in: rect)
            return
        }
        context.saveGState()
        context.translateBy(x: 0, y: rect.minY + rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(part, in: rect)
        context.restoreGState()
    }

    private func chunk(_ index: Int) -> CGContext? {
        if let chunk = chunks[index] { return chunk }
        guard let chunk = makeContext(height: chunkHeight) else { return nil }
        chunks[index] = chunk
        return chunk
    }

    /// A bitmap that drawing replaces what is in it, without scaling or smoothing.
    private func makeContext(height: Int) -> CGContext? {
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: Self.bitmapInfo)
        else { return nil }
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        return context
    }
}
