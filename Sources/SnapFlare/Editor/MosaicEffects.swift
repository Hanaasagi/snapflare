import CoreGraphics
import OSLog

private let log = Logger(subsystem: "io.github.hanaasagi.snapflare", category: "editor")

/// The pictures the mosaics of one screenshot are drawn from (F-005, ADR-020), kept so that each
/// is made once, for as long as nothing under its mosaic changes.
///
/// A mosaic shows what is under it with its effect. What is under it is the screenshot with the
/// annotations that were drawn before it, the mosaics among them, so a mosaic hides an arrow that
/// is below it as well as the screenshot, and a mosaic over a mosaic works on what the first
/// left. The picture is made from that, for the whole image: the stroke only decides what shows.
/// Moving the stroke, or drawing it on, therefore costs nothing.
///
/// What a picture is made from is the annotations below the mosaic, its effect and the size its
/// strength comes to in pixels (strengths that come to the same size share one picture, M10.8);
/// when one of them changes the picture is made again, and not before. A picture that could not
/// be made is not tried again until one of them changes.
///
/// There is a slot for each mosaic, and one picture in each, so the memory is the pictures of
/// the mosaics there are. It is not safe to use from two threads at once: the canvas has one for
/// the main thread, and an export makes its own.
///
/// The regions of the automatic mosaic (F-103) are different: a region covers the screenshot
/// itself, wherever it is in the order of the annotations, so it needs no picture of its own.
/// One picture of the screenshot for each effect and strength serves every region that has them,
/// whether there are two of them or two hundred; see `basePicture(effect:strength:)`.
final class MosaicEffects {
    /// Makes the picture of `effect` and `strength` from `image`, which is `scale` pixels to the
    /// image point: `MosaicPicture.make`, unless a test puts another in its place.
    typealias PictureMaker = (
        _ image: CGImage, _ effect: MosaicEffect, _ strength: MosaicStrength, _ scale: CGFloat
    ) -> CGImage?

    /// What a picture was made from, and the picture; nil for one that could not be made.
    private struct Slot {
        let below: [Annotation]
        let look: Look
        let picture: CGImage?
    }

    /// What makes a picture what it is, besides what it is made from: the effect, and the size
    /// in pixels that the strength comes to at the scale of the screenshot. The strength is a
    /// percentage (M10.8), and strengths that come to the same size make the same picture, so
    /// they share it: a drag of the slider through twenty percentages makes as many pictures as
    /// the sizes it goes through, and not one for each percent.
    private struct Look: Hashable {
        let effect: MosaicEffect
        let pixels: Int
    }

    /// The look that `effect` and `strength` come to on this screenshot.
    private func look(_ effect: MosaicEffect, _ strength: MosaicStrength) -> Look {
        Look(
            effect: effect,
            pixels: MosaicPicture.pixels(of: strength, effect: effect, scale: shot.scale))
    }

    /// The picture for one key; nil for one that could not be made.
    private struct Base {
        let picture: CGImage?
    }

    let shot: Shot
    private let pictureMaker: PictureMaker
    private var slots: [Annotation.ID: Slot] = [:]
    private var bases: [Look: Base] = [:]

    init(
        shot: Shot,
        makePicture: @escaping PictureMaker = {
            MosaicPicture.make(from: $0, effect: $1, strength: $2, scale: $3)
        }
    ) {
        self.shot = shot
        pictureMaker = makePicture
    }

    /// The image as a rectangle of image points: what a mosaic is let through inside of.
    var imageBounds: CGRect { CGRect(origin: .zero, size: shot.pointSize) }

    /// The picture for `mosaic`, which has `below` under it: the annotations before it, from the
    /// bottom up. Nil when it could not be made.
    func picture(for mosaic: Annotation, below: ArraySlice<Annotation>) -> CGImage? {
        let style = mosaic.style
        let look = look(style.effect, style.strength)
        if let slot = slots[mosaic.id], slot.look == look, slot.below.elementsEqual(below) {
            return slot.picture
        }
        let picture = buildPicture(for: mosaic, below: below)
        slots[mosaic.id] = Slot(below: Array(below), look: look, picture: picture)
        return picture
    }

    /// Lets go of the pictures of the mosaics that are not in `ids`, which are the ones that
    /// were deleted, or never drawn because the drag was cancelled.
    func keep(only ids: Set<Annotation.ID>) {
        slots = slots.filter { ids.contains($0.key) }
    }

    /// The screenshot itself under `effect` at `strength`, for the regions that have them. It is
    /// made the first time it is asked for, whatever else is drawn on the screenshot: a region
    /// covers the screenshot, not the annotations under it. Nil when it could not be made, which
    /// is not tried again until `keepBases(for:)` lets go of it.
    func basePicture(effect: MosaicEffect, strength: MosaicStrength) -> CGImage? {
        let key = look(effect, strength)
        if let base = bases[key] { return base.picture }

        #if DEBUG
            let clock = ContinuousClock()
            let began = clock.now
        #endif
        let picture = pictureMaker(shot.image, effect, strength, shot.scale)
        #if DEBUG
            if let picture {
                log.info(
                    """
                    region picture: \(effect.rawValue, privacy: .public) \
                    \(strength.percent, privacy: .public) %, \(picture.width) × \(picture.height) px, \
                    \((clock.now - began).milliseconds, format: .fixed(precision: 1)) ms
                    """)
            }
        #endif
        if picture == nil { logFailure(effect, strength) }
        bases[key] = Base(picture: picture)
        return picture
    }

    /// Lets go of the pictures of the screenshot that no region of `annotations` has the effect
    /// and the strength of: the regions were deleted, or given another style. A mosaic of the
    /// strokes keeps none.
    func keepBases(for annotations: [Annotation]) {
        let regions = annotations.filter { $0.kind == .region }
        let used = Set(regions.map { look($0.style.effect, $0.style.strength) })
        bases = bases.filter { used.contains($0.key) }
    }

    private func buildPicture(for mosaic: Annotation, below: ArraySlice<Annotation>) -> CGImage? {
        let effect = mosaic.style.effect
        let strength = mosaic.style.strength
        #if DEBUG
            let clock = ContinuousClock()
            let began = clock.now
        #endif

        // The screenshot itself when nothing is below, and that is not copied. Otherwise the
        // screenshot with the annotations, which makes the mosaics among them from our own
        // slots, the ones below this one before it.
        guard let under = Renderer.render(shot, annotations: Array(below), mosaics: self) else {
            logFailure(effect, strength)
            return nil
        }
        #if DEBUG
            let rendered = clock.now
        #endif
        guard let picture = pictureMaker(under.image, effect, strength, shot.scale) else {
            logFailure(effect, strength)
            return nil
        }
        #if DEBUG
            log.info(
                """
                mosaic picture: \(effect.rawValue, privacy: .public) \
                \(strength.percent, privacy: .public) % over \(below.count) annotations, \
                \(picture.width) × \(picture.height) px, \
                under \((rendered - began).milliseconds, format: .fixed(precision: 1)) ms, \
                picture \((clock.now - rendered).milliseconds, format: .fixed(precision: 1)) ms
                """)
        #endif
        return picture
    }

    private func logFailure(_ effect: MosaicEffect, _ strength: MosaicStrength) {
        log.error(
            """
            mosaic picture could not be made: \(effect.rawValue, privacy: .public) \
            \(strength.percent, privacy: .public) %, \(self.shot.image.width) × \
            \(self.shot.image.height) px
            """)
    }
}

#if DEBUG
    extension Duration {
        fileprivate var milliseconds: Double {
            Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
        }
    }
#endif
