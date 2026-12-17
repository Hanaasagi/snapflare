import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("MosaicEffects")
struct MosaicEffectsTests {
    /// What the tests put in place of the maker of pictures: it counts the calls, keeps what it
    /// was given, and makes a picture of its own each time, so that two calls can be told apart.
    private final class Recorder {
        struct Call {
            let image: CGImage
            let effect: MosaicEffect
            let strength: MosaicStrength
            let scale: CGFloat
        }

        private(set) var calls: [Call] = []
        /// Nothing can be made.
        var fails = false
        /// The effects that cannot be made.
        var failing: Set<MosaicEffect> = []

        func make(
            _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, _ scale: CGFloat
        ) -> CGImage? {
            calls.append(Call(image: image, effect: effect, strength: strength, scale: scale))
            if fails || failing.contains(effect) { return nil }
            return TestImages.flat(width: 2, height: 2, red: 0.5, green: 0.5, blue: 0.5)
        }
    }

    /// 240 × 120 pixels, red on the left and blue on the right, at scale 2.
    private let shot = Shot(image: TestImages.redBlue(width: 240, height: 120), scale: 2)

    /// What is below a mosaic that has nothing under it.
    private let nothing: ArraySlice<Annotation> = []

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func makeEffects(_ recorder: Recorder, shot: Shot? = nil) -> MosaicEffects {
        MosaicEffects(shot: shot ?? self.shot, makePicture: recorder.make)
    }

    private func makeMosaic(
        id: Annotation.ID, from start: CGPoint = CGPoint(x: 10, y: 30),
        to end: CGPoint = CGPoint(x: 90, y: 30), effect: MosaicEffect = .pixelate,
        strength: MosaicStrength = .medium
    ) -> Annotation {
        Annotation(
            id: id, kind: .mosaic, start: start, end: end, points: [start, end],
            style: AnnotationStyle(effect: effect, strength: strength))
    }

    private func arrow(id: Annotation.ID = 1, to end: CGPoint = CGPoint(x: 90, y: 10)) -> Annotation
    {
        Annotation(
            id: id, kind: .arrow, start: point(10, 10), end: end,
            style: AnnotationStyle(color: .green))
    }

    // MARK: When a picture is made

    @Test("a picture is made the first time, and then kept")
    func madeOnceAndKept() throws {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let mosaic = makeMosaic(id: 10)

        let first = try #require(effects.picture(for: mosaic, below: nothing))
        #expect(recorder.calls.count == 1)
        let again = try #require(effects.picture(for: mosaic, below: nothing))
        #expect(recorder.calls.count == 1)
        #expect(again === first)
    }

    @Test("the maker is given the effect, the strength and the scale of the screenshot")
    func whatTheMakerIsGiven() {
        for scale in [1, 2] as [CGFloat] {
            let recorder = Recorder()
            let sized = Shot(image: shot.image, scale: scale)
            _ = makeEffects(recorder, shot: sized).picture(
                for: makeMosaic(id: 10, effect: .blur, strength: .strong), below: nothing)
            #expect(recorder.calls.count == 1)
            #expect(recorder.calls.first?.effect == .blur)
            #expect(recorder.calls.first?.strength == .strong)
            #expect(recorder.calls.first?.scale == scale)
        }
    }

    @Test("with nothing below it a mosaic is made from the screenshot itself, which is not copied")
    func nothingBelow() {
        let recorder = Recorder()
        _ = makeEffects(recorder).picture(for: makeMosaic(id: 10), below: nothing)
        #expect(recorder.calls.first?.image === shot.image)
    }

    @Test("with annotations below it a mosaic is made from the screenshot with them drawn on it")
    func somethingBelow() throws {
        let recorder = Recorder()
        let below = [arrow()]
        _ = makeEffects(recorder).picture(for: makeMosaic(id: 10), below: below[...])

        let given = try #require(recorder.calls.first?.image)
        #expect(given !== shot.image)
        #expect(given.width == 240 && given.height == 120)
        // It is what the export makes of the same annotations, pixel for pixel.
        let exported = try #require(Renderer.render(shot, annotations: below))
        let (made, expected) = (RenderedImage(given), RenderedImage(exported.image))
        let whole = CGRect(x: 0, y: 0, width: 240, height: 120)
        #expect(made.differences(from: expected, in: whole, tolerance: 0) == 0)
        // And the arrow is in it.
        let drawn = made.differences(from: RenderedImage(shot.image), in: whole, tolerance: 0)
        #expect(drawn > 0)
    }

    // MARK: When it is made again

    @Test("what the mosaic does itself does not make its picture again: the stroke grows or moves")
    func theStrokeIsNotWhatItIsMadeFrom() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        _ = effects.picture(for: makeMosaic(id: 10), below: nothing)
        _ = effects.picture(
            for: makeMosaic(id: 10, from: point(10, 30), to: point(100, 40)), below: nothing)
        _ = effects.picture(
            for: makeMosaic(id: 10, from: point(20, 50), to: point(40, 55)), below: nothing)
        #expect(recorder.calls.count == 1)
    }

    @Test("another effect or another strength makes it again, and going back makes it again")
    func effectAndStrength() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        _ = effects.picture(for: makeMosaic(id: 10), below: nothing)
        _ = effects.picture(for: makeMosaic(id: 10, effect: .blur), below: nothing)
        #expect(recorder.calls.count == 2)
        #expect(recorder.calls.last?.effect == .blur)
        _ = effects.picture(for: makeMosaic(id: 10, effect: .blur, strength: .weak), below: nothing)
        #expect(recorder.calls.count == 3)
        #expect(recorder.calls.last?.strength == .weak)
        _ = effects.picture(for: makeMosaic(id: 10), below: nothing)
        #expect(recorder.calls.count == 4)
        // The same again is kept.
        _ = effects.picture(for: makeMosaic(id: 10), below: nothing)
        #expect(recorder.calls.count == 4)
    }

    @Test("strengths that come to the same size in pixels share a picture, and the next size not")
    func sameSizeSharesThePicture() {
        // At 2 pixels to the point 25 and 26 percent are the same blocks, of 16 pixels, and the
        // same blur, of 20: and 27 is blocks of 17 and a blur of 21 (M10.8).
        for effect in MosaicEffect.allCases {
            let recorder = Recorder()
            let effects = makeEffects(recorder)
            func picture(_ percent: Int) -> CGImage? {
                effects.picture(
                    for: makeMosaic(
                        id: 10, effect: effect, strength: MosaicStrength(percent: percent)),
                    below: nothing)
            }

            let first = picture(25)
            #expect(picture(26) === first, "\(effect)")
            #expect(recorder.calls.count == 1, "\(effect)")
            #expect(picture(27) !== first, "\(effect)")
            #expect(recorder.calls.count == 2, "\(effect)")
        }
    }

    @Test("a drag of the strength from 25 to 100 makes a picture for each block size it passes")
    func aDragMakesOnePictureForEachSize() {
        // The blocks grow from 8 points to 28, which is from 16 pixels to 56 at 2 to the point,
        // and the strength goes through every size of them on its way: 41 pictures, and not one
        // for each of the 76 percentages.
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        for percent in MosaicStrength.range {
            _ = effects.picture(
                for: makeMosaic(id: 10, strength: MosaicStrength(percent: percent)),
                below: nothing)
        }
        #expect(recorder.calls.count == 41)
        // The picture at the end is the one of the strength that the drag ended on.
        #expect(recorder.calls.last?.strength == MosaicStrength(percent: 100))
    }

    @Test("a change to what is below makes it again: moved, restyled, removed, added")
    func belowChanges() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let mosaic = makeMosaic(id: 10)
        var below = [arrow()]
        _ = effects.picture(for: mosaic, below: below[...])
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 1)

        below[0].end = point(95, 10)  // moved
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 2)

        below[0].style.color = .blue  // restyled
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 3)

        below.append(arrow(id: 2))  // added
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 4)

        below.removeAll()  // removed, which is what an undo does too
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 5)
        #expect(recorder.calls.last?.image === shot.image)

        // Put back as it was, which is what a redo does.
        below = [arrow()]
        _ = effects.picture(for: mosaic, below: below[...])
        #expect(recorder.calls.count == 6)
    }

    @Test("what is drawn above a mosaic, or elsewhere in the list, is not what it is made from")
    func aboveIsNotBelow() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let mosaic = makeMosaic(id: 10)
        // The list is [arrow, mosaic, more]; the mosaic sees the arrow only, whatever follows.
        let list = [arrow(), mosaic, arrow(id: 3, to: point(50, 50))]
        _ = effects.picture(for: mosaic, below: list[..<1])
        var longer = list
        longer.append(arrow(id: 4))
        _ = effects.picture(for: mosaic, below: longer[..<1])
        #expect(recorder.calls.count == 1)
    }

    // MARK: Mosaics over mosaics

    @Test("a mosaic below another is made first, and the one above is made from its result")
    func mosaicOverMosaic() throws {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let lower = makeMosaic(id: 10)
        let upper = makeMosaic(id: 11, effect: .blur)
        let list = [lower, upper]

        _ = effects.picture(for: upper, below: list[..<1])
        // The lower one from the screenshot itself, then the upper one from the screenshot with
        // the lower one drawn on it.
        try #require(recorder.calls.count == 2)
        #expect(recorder.calls[0].image === shot.image)
        #expect(recorder.calls[0].effect == .pixelate)
        #expect(recorder.calls[1].image !== shot.image)
        #expect(recorder.calls[1].effect == .blur)

        // Both are kept now.
        _ = effects.picture(for: upper, below: list[..<1])
        _ = effects.picture(for: lower, below: nothing)
        #expect(recorder.calls.count == 2)
    }

    @Test("changing the lower mosaic makes the upper one again, and the upper one leaves it alone")
    func slotsAreApart() throws {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        var lower = makeMosaic(id: 10)
        var upper = makeMosaic(id: 11)
        _ = effects.picture(for: upper, below: [lower][...])
        #expect(recorder.calls.count == 2)

        // The upper one is what the user changes: only it is made again.
        upper.style.strength = .strong
        _ = effects.picture(for: upper, below: [lower][...])
        #expect(recorder.calls.count == 3)
        #expect(recorder.calls.last?.strength == .strong)
        _ = effects.picture(for: lower, below: nothing)
        #expect(recorder.calls.count == 3)

        // The lower one is: it is made again, and so is the upper one, which is made from it.
        lower.style.effect = .blur
        _ = effects.picture(for: upper, below: [lower][...])
        try #require(recorder.calls.count == 5)
        #expect(recorder.calls[3].effect == .blur)
        #expect(recorder.calls[4].strength == .strong)

        // Moving the lower stroke changes what is under the upper one, though not its picture.
        lower.points = [point(10, 50), point(60, 55)]
        _ = effects.picture(for: upper, below: [lower][...])
        try #require(recorder.calls.count == 6)
        #expect(recorder.calls[5].strength == .strong)
        _ = effects.picture(for: lower, below: nothing)
        #expect(recorder.calls.count == 6)
    }

    // MARK: When it cannot be made

    @Test("a picture that cannot be made is nil, and is not tried again for the same input")
    func failures() {
        let recorder = Recorder()
        recorder.fails = true
        let effects = makeEffects(recorder)
        let mosaic = makeMosaic(id: 10)

        #expect(effects.picture(for: mosaic, below: nothing) == nil)
        #expect(effects.picture(for: mosaic, below: nothing) == nil)
        #expect(recorder.calls.count == 1)

        // Another input is another try, which may work.
        recorder.fails = false
        #expect(effects.picture(for: mosaic, below: [arrow()][...]) != nil)
        #expect(recorder.calls.count == 2)
        // And the one that did not is made again by whoever asks: an export has its own.
        let other = makeEffects(recorder)
        #expect(other.picture(for: mosaic, below: nothing) != nil)
        #expect(recorder.calls.count == 3)
    }

    @Test("a mosaic below another that cannot be made is gray in what the one above is made from")
    func lowerFails() throws {
        let recorder = Recorder()
        recorder.failing = [.pixelate]
        let effects = makeEffects(recorder)
        let lower = makeMosaic(id: 10)
        let upper = makeMosaic(id: 11, effect: .blur)

        // The lower one fails, and the renderer fills its stroke with gray; the upper one is made
        // from that, and works.
        #expect(effects.picture(for: upper, below: [lower][...]) != nil)
        #expect(recorder.calls.count == 2)
        let given = RenderedImage(try #require(recorder.calls.last?.image))
        // The middle of the lower stroke: (50, 30) points, which is the pixel (100, 60).
        let pixel = given.pixel(column: 100, row: 60)
        #expect(abs(Int(pixel.red) - 128) <= 2 && abs(Int(pixel.green) - 128) <= 2)
        #expect(abs(Int(pixel.blue) - 128) <= 2 && pixel.alpha == 255)
    }

    // MARK: Letting go

    @Test("a picture is let go with its mosaic, and made again if the mosaic comes back")
    func keepOnly() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let first = makeMosaic(id: 10)
        let second = makeMosaic(id: 11)
        _ = effects.picture(for: first, below: nothing)
        _ = effects.picture(for: second, below: nothing)
        #expect(recorder.calls.count == 2)

        effects.keep(only: [10])
        _ = effects.picture(for: first, below: nothing)
        #expect(recorder.calls.count == 2)
        _ = effects.picture(for: second, below: nothing)
        #expect(recorder.calls.count == 3)

        effects.keep(only: [])
        _ = effects.picture(for: first, below: nothing)
        #expect(recorder.calls.count == 4)
    }

    @Test("the bounds of the picture are the image in points")
    func bounds() {
        #expect(makeEffects(Recorder()).imageBounds == CGRect(x: 0, y: 0, width: 120, height: 60))
    }
}
