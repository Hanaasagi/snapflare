import CoreGraphics
import Testing

@testable import SnapFlare

/// The pictures the regions of the automatic mosaic (F-103) are drawn from. A region covers the
/// screenshot itself, so one picture of the screenshot serves every region of an effect and a
/// strength, however many there are; it is made once and kept until no region uses it.
@Suite("MosaicEffectsRegion")
struct MosaicEffectsRegionTests {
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

        func make(
            _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, _ scale: CGFloat
        ) -> CGImage? {
            calls.append(Call(image: image, effect: effect, strength: strength, scale: scale))
            if fails { return nil }
            return TestImages.flat(width: 2, height: 2, red: 0.5, green: 0.5, blue: 0.5)
        }
    }

    /// 240 × 120 pixels, red on the left and blue on the right, at scale 2.
    private let shot = Shot(image: TestImages.redBlue(width: 240, height: 120), scale: 2)

    private func makeEffects(_ recorder: Recorder) -> MosaicEffects {
        MosaicEffects(shot: shot, makePicture: recorder.make)
    }

    private func region(
        id: Annotation.ID = 1, effect: MosaicEffect = .pixelate, strength: MosaicStrength = .strong
    ) -> Annotation {
        Annotation(
            id: id, kind: .region, start: CGPoint(x: 10, y: 10), end: CGPoint(x: 60, y: 30),
            style: AnnotationStyle(effect: effect, strength: strength), isAuto: true)
    }

    private func mosaic(
        id: Annotation.ID, effect: MosaicEffect = .pixelate, strength: MosaicStrength = .strong
    ) -> Annotation {
        Annotation(
            id: id, kind: .mosaic, start: CGPoint(x: 10, y: 10), end: CGPoint(x: 60, y: 10),
            points: [CGPoint(x: 10, y: 10), CGPoint(x: 60, y: 10)],
            style: AnnotationStyle(effect: effect, strength: strength))
    }

    // MARK: When a picture is made

    @Test("the picture is made the first time it is asked for, and then kept")
    func madeOnceAndKept() throws {
        let recorder = Recorder()
        let effects = makeEffects(recorder)

        let first = try #require(effects.basePicture(effect: .pixelate, strength: .strong))
        #expect(recorder.calls.count == 1)
        let again = try #require(effects.basePicture(effect: .pixelate, strength: .strong))
        #expect(recorder.calls.count == 1)
        #expect(again === first)
    }

    @Test("it is made from the screenshot itself, with the effect, the strength and the scale")
    func madeFromTheScreenshot() throws {
        for scale in [1, 2] as [CGFloat] {
            let recorder = Recorder()
            let sized = Shot(image: shot.image, scale: scale)
            let effects = MosaicEffects(shot: sized, makePicture: recorder.make)
            _ = effects.basePicture(effect: .blur, strength: .weak)

            let call = try #require(recorder.calls.first)
            #expect(recorder.calls.count == 1)
            #expect(call.image === shot.image)
            #expect(call.effect == .blur)
            #expect(call.strength == .weak)
            #expect(call.scale == scale)
        }
    }

    @Test("each effect and each strength has a picture of its own")
    func eachCombinationHasItsOwn() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        let combinations: [(MosaicEffect, MosaicStrength)] = [
            (.pixelate, .strong), (.blur, .strong), (.pixelate, .weak),
        ]
        for (effect, strength) in combinations {
            _ = effects.basePicture(effect: effect, strength: strength)
        }
        #expect(recorder.calls.count == 3)
        for (effect, strength) in combinations {
            _ = effects.basePicture(effect: effect, strength: strength)
        }
        #expect(recorder.calls.count == 3)
    }

    @Test("strengths that come to the same size in pixels are one picture of the screenshot")
    func sameSizeIsOnePicture() {
        // 25 and 26 percent are the same blocks at 2 pixels to the point; 27 is not (M10.8).
        let recorder = Recorder()
        let effects = makeEffects(recorder)

        let first = effects.basePicture(effect: .pixelate, strength: MosaicStrength(percent: 25))
        let second = effects.basePicture(effect: .pixelate, strength: MosaicStrength(percent: 26))
        #expect(first === second)
        #expect(recorder.calls.count == 1)
        _ = effects.basePicture(effect: .pixelate, strength: MosaicStrength(percent: 27))
        #expect(recorder.calls.count == 2)

        // A region of 26 percent keeps the picture that 25 made, and lets go of the other.
        effects.keepBases(for: [region(strength: MosaicStrength(percent: 26))])
        _ = effects.basePicture(effect: .pixelate, strength: MosaicStrength(percent: 25))
        #expect(recorder.calls.count == 2)
        _ = effects.basePicture(effect: .pixelate, strength: MosaicStrength(percent: 27))
        #expect(recorder.calls.count == 3)
    }

    @Test("a picture that could not be made is not tried again")
    func failureIsKept() {
        let recorder = Recorder()
        recorder.fails = true
        let effects = makeEffects(recorder)

        #expect(effects.basePicture(effect: .pixelate, strength: .strong) == nil)
        #expect(effects.basePicture(effect: .pixelate, strength: .strong) == nil)
        #expect(recorder.calls.count == 1)
    }

    // MARK: When a picture is let go of

    @Test("the pictures that no region uses are let go of, and the others stay")
    func unusedPicturesAreLetGoOf() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        _ = effects.basePicture(effect: .pixelate, strength: .strong)
        _ = effects.basePicture(effect: .blur, strength: .weak)
        #expect(recorder.calls.count == 2)

        effects.keepBases(for: [region(effect: .pixelate, strength: .strong)])

        _ = effects.basePicture(effect: .pixelate, strength: .strong)
        #expect(recorder.calls.count == 2)
        _ = effects.basePicture(effect: .blur, strength: .weak)
        #expect(recorder.calls.count == 3)
    }

    @Test("a mosaic does not keep a picture of the screenshot: only a region does")
    func onlyRegionsKeepPictures() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        _ = effects.basePicture(effect: .pixelate, strength: .strong)

        effects.keepBases(for: [mosaic(id: 2, effect: .pixelate, strength: .strong)])

        _ = effects.basePicture(effect: .pixelate, strength: .strong)
        #expect(recorder.calls.count == 2)
    }

    @Test("when no region is left no picture is kept, and one that failed is tried again")
    func aFailureIsForgottenWithTheRegions() throws {
        let recorder = Recorder()
        recorder.fails = true
        let effects = makeEffects(recorder)
        #expect(effects.basePicture(effect: .pixelate, strength: .strong) == nil)

        effects.keepBases(for: [])
        recorder.fails = false

        #expect(effects.basePicture(effect: .pixelate, strength: .strong) != nil)
        #expect(recorder.calls.count == 2)
    }

    @Test("the pictures of the mosaics are let go of on their own, and these stay")
    func mosaicSlotsAreSeparate() {
        let recorder = Recorder()
        let effects = makeEffects(recorder)
        _ = effects.basePicture(effect: .pixelate, strength: .strong)

        effects.keep(only: [])

        _ = effects.basePicture(effect: .pixelate, strength: .strong)
        #expect(recorder.calls.count == 1)
    }
}
