import CoreGraphics
import Testing

@testable import SnapFlare

/// What the renderer leaves out when only a part of the picture is drawn (F-005): while a stroke
/// is drawn the canvas asks for just the part the stroke changes, and what is not in it is not
/// worth the work of its path, or of the picture of its mosaic.
@Suite("RendererCulling")
struct RendererCullingTests {
    private static let width = 200
    private static let height = 100

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// 200 × 100 points of noise, so that a mosaic always differs from what is under it.
    private func shot() -> Shot {
        Shot(image: TestImages.noise(width: Self.width, height: Self.height), scale: 1)
    }

    /// Counts the pictures of mosaics it is asked for, and makes them as the app does.
    private final class PictureCounter {
        private(set) var count = 0

        func make(
            _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, _ scale: CGFloat
        ) -> CGImage? {
            count += 1
            return MosaicPicture.make(from: image, effect: effect, strength: strength, scale: scale)
        }
    }

    /// A bitmap of one pixel to the point with the screenshot in it, turned the way the canvas
    /// is: the origin is at the top left and y grows downward.
    private func makeContext(_ shot: Shot) -> CGContext {
        let context = CGContext(
            data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(shot.image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        context.translateBy(x: 0, y: CGFloat(Self.height))
        context.scaleBy(x: 1, y: -1)
        return context
    }

    private func mosaic(
        id: Annotation.ID = 1, _ points: [CGPoint], width: AnnotationWidth = .medium
    ) -> Annotation {
        Annotation(
            id: id, kind: .mosaic, start: points.first ?? .zero, end: points.last ?? .zero,
            points: points, style: AnnotationStyle(width: width))
    }

    // MARK: What is not made

    @Test("a mosaic outside the part that is drawn is not made, and one inside it is")
    func mosaicOutside() {
        let screenshot = shot()
        let counter = PictureCounter()
        let effects = MosaicEffects(shot: screenshot, makePicture: counter.make)
        let context = makeContext(screenshot)
        context.clip(to: CGRect(x: 0, y: 0, width: 60, height: 100))

        Renderer.draw(
            [mosaic(id: 1, [point(150, 40), point(170, 50), point(180, 60)])], in: context,
            mosaics: effects)
        #expect(counter.count == 0)

        Renderer.draw(
            [mosaic(id: 2, [point(10, 40), point(30, 50), point(40, 60)])], in: context,
            mosaics: effects)
        #expect(counter.count == 1)
    }

    @Test("the brush counts: a stroke whose edge reaches into the part is drawn")
    func edgeCounts() {
        let screenshot = shot()
        let counter = PictureCounter()
        let effects = MosaicEffects(shot: screenshot, makePicture: counter.make)
        let context = makeContext(screenshot)
        context.clip(to: CGRect(x: 0, y: 0, width: 60, height: 100))

        // A medium brush is 28 points wide, so a stroke along x = 70 paints from x = 56.
        Renderer.draw(
            [mosaic(id: 1, [point(70, 20), point(70, 40), point(70, 60)])], in: context,
            mosaics: effects)
        #expect(counter.count == 1)

        // And one along x = 75 from x = 61, which is outside.
        Renderer.draw(
            [mosaic(id: 2, [point(75, 20), point(75, 40), point(75, 60)])], in: context,
            mosaics: effects)
        #expect(counter.count == 1)
    }

    @Test("a picture that is drawn whole leaves nothing out")
    func wholePicture() {
        let screenshot = shot()
        let counter = PictureCounter()
        let effects = MosaicEffects(shot: screenshot, makePicture: counter.make)
        let context = makeContext(screenshot)

        // At each end of the picture, and the corners of it, which are painted half out of it.
        Renderer.draw(
            [
                mosaic(id: 1, [point(0, 0), point(10, 10), point(20, 0)]),
                mosaic(id: 2, [point(200, 100), point(190, 90), point(180, 100)]),
            ], in: context, mosaics: effects)
        #expect(counter.count == 2)
    }

    // MARK: What is drawn is the same

    /// Pseudo-random numbers from a seed, so that a failure can be run again.
    private struct Numbers {
        var state: UInt64

        mutating func next(_ upperBound: CGFloat) -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) % 10_000) / 10_000 * upperBound
        }
    }

    /// A made-up annotation of each kind, somewhere in the picture.
    private func annotations(seed: UInt64) -> [Annotation] {
        var numbers = Numbers(state: seed)
        let colors = AnnotationColor.allCases
        let widths = AnnotationWidth.allCases
        var result: [Annotation] = []
        for id in 1...7 {
            let style = AnnotationStyle(
                color: colors[Int(numbers.next(CGFloat(colors.count)))],
                width: widths[Int(numbers.next(CGFloat(widths.count)))],
                isFilled: numbers.next(2) < 1)
            let kinds: [AnnotationKind] = [
                .arrow, .rectangle, .ellipse, .pen, .mosaic, .pen, .mosaic,
            ]
            let kind = kinds[id - 1]
            if kind.isStroke {
                var current = point(numbers.next(200), numbers.next(100))
                var points = [current]
                for _ in 0..<(8 + Int(numbers.next(30))) {
                    current = point(
                        min(max(current.x + numbers.next(30) - 15, 0), 200),
                        min(max(current.y + numbers.next(30) - 15, 0), 100))
                    points.append(current)
                }
                result.append(
                    Annotation(
                        id: id, kind: kind, start: points[0], end: points[points.count - 1],
                        points: points, style: style))
            } else {
                result.append(
                    Annotation(
                        id: id, kind: kind, start: point(numbers.next(200), numbers.next(100)),
                        end: point(numbers.next(200), numbers.next(100)), style: style))
            }
        }
        return result
    }

    /// The pixels of the picture with `annotations` drawn on it, in the part `clip` if there is
    /// one, as rows from the top.
    private func pixels(_ annotations: [Annotation], clip: CGRect?) -> [UInt8] {
        let screenshot = shot()
        let context = makeContext(screenshot)
        if let clip { context.clip(to: clip) }
        Renderer.draw(annotations, in: context, mosaics: MosaicEffects(shot: screenshot))
        // Four bytes to the pixel and no padding, which the comparison below counts on.
        precondition(context.bytesPerRow == Self.width * 4)
        let data = context.data!.assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: data, count: context.bytesPerRow * Self.height))
    }

    @Test("what is drawn in a part is what the whole picture has there, whatever is left out")
    func partIsTheWholeThere() {
        let parts = [
            CGRect(x: 0, y: 0, width: 200, height: 100), CGRect(x: 0, y: 0, width: 60, height: 100),
            CGRect(x: 100, y: 0, width: 100, height: 40),
            CGRect(x: 30, y: 30, width: 40, height: 40),
            CGRect(x: 150, y: 80, width: 50, height: 20), CGRect(x: 90, y: 45, width: 6, height: 6),
        ]
        let bytesPerRow = Self.width * 4
        var compared = 0
        var different = 0
        for seed in 1...8 as ClosedRange<UInt64> {
            let drawn = annotations(seed: seed)
            let whole = pixels(drawn, clip: nil)
            for part in parts {
                let piece = pixels(drawn, clip: part)
                for row in Int(part.minY)..<Int(part.maxY) {
                    for column in Int(part.minX)..<Int(part.maxX) {
                        let offset = row * bytesPerRow + column * 4
                        compared += 1
                        // The soft edge of a line comes out a level or two off when there is
                        // another clip round it; what is left out would be off by far more.
                        let off = (0..<4).map {
                            abs(Int(whole[offset + $0]) - Int(piece[offset + $0]))
                        }
                        if off.contains(where: { $0 > 8 }) { different += 1 }
                    }
                }
            }
        }
        #expect(compared > 200_000)
        #expect(different == 0)
    }
}
