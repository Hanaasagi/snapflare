import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

/// The same searches as the other tests of the scrolling capture, on a page of text that the system
/// draws: glyphs with smooth edges, words of different lengths, lines that look alike and paragraphs
/// between them. Nothing here depends on what the glyphs look like, only on there being text.
struct ScrollRenderedTextTests {
    private static let words = [
        "the", "of", "and", "to", "in", "is", "that", "for", "it", "as", "with", "was", "on", "be",
        "by", "at", "this", "have", "from", "or", "one", "had", "not", "but", "what", "all", "were",
        "when", "we", "there", "can", "an", "your", "which", "their", "said", "if", "do", "will",
        "each", "about", "how", "up", "out", "them", "then", "she", "many", "some", "so", "these",
        "would", "other", "into", "has", "more", "her", "two", "like", "him", "see", "time",
        "could",
    ]

    /// A page of lines of text, `width` by `height` pixels, drawn at `scale` pixels to the point.
    private static func textPage(width: Int, height: Int, scale: CGFloat) -> ScrollDocument {
        var random = ScrollRandom(seed: 21)
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: ScrollPicture.bitmapInfo)!
            context.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor(calibratedWhite: 0.1, alpha: 1),
            ]
            var y: CGFloat = 8
            while y < CGFloat(height) / scale - 20 {
                if Int.random(in: 0..<9, using: &random) == 0 {
                    y += 18
                    continue
                }
                let line = (0..<Int.random(in: 6...12, using: &random))
                    .map { _ in words[Int.random(in: 0..<words.count, using: &random)] }
                    .joined(separator: " ")
                (line as NSString).draw(at: CGPoint(x: 10, y: y), withAttributes: attributes)
                y += 18
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        return ScrollDocument(width: width, bytes: bytes)
    }

    @Test("the distance that text moved is found exactly, at one and at two pixels to the point")
    func distances() throws {
        for (width, scale) in [(400, CGFloat(1)), (800, CGFloat(2))] {
            let page = Self.textPage(width: width, height: 2_400, scale: scale)
            let scene = ScrollScene(page: page, height: 400)
            var random = ScrollRandom(seed: 5)
            for _ in 0..<25 {
                let first = Int.random(in: 100..<1_800, using: &random)
                let distance = Int.random(in: -200...200, using: &random)
                let result = ScrollShiftEstimator().estimate(
                    from: try #require(ScrollProbe(scene.frame(at: first))),
                    to: try #require(ScrollProbe(scene.frame(at: first + distance))),
                    bands: .none)
                #expect(result == (distance == 0 ? .unchanged : .moved(distance)))
            }
        }
    }

    @Test("frames of text that were scrolled forward, back and not at all make the page")
    func stitching() throws {
        let page = Self.textPage(width: 400, height: 2_400, scale: 1)
        let scene = ScrollScene(page: page, height: 400)
        let offsets = [
            0, 120, 250, 190, 330, 330, 470, 600, 540, 700, 820, 960, 900, 1_050, 1_190, 1_330,
            1_270, 1_420,
        ]
        let stitcher = try #require(ScrollStitcher(firstFrame: scene.frame(at: offsets[0])))
        var unmatched = 0
        for offset in offsets.dropFirst() {
            if case .unmatched = stitcher.add(scene.frame(at: offset)) { unmatched += 1 }
        }
        #expect(unmatched == 0)
        let result = try #require(stitcher.finish())
        #expect(result.image.height == 1_420 + 400)
        #expect(ScrollPicture.bytes(of: result.image) == scene.expectedPicture(through: 1_420))
    }
}
