import AppKit
import QuartzCore
import Testing

@testable import SnapFlare

/// The veil over the picture while the automatic mosaic detects (F-103): a faint wash with a band
/// that sweeps across it, white over every picture, and over a light one with the picture dimmed
/// a little under it. How it moves and how it looks are for its Previews and for L4. What is
/// tested here is what it does: that it is seen over a light picture only because of the dimming,
/// which is the reason for it; that the band is one animation of a layer of its own, which is
/// what keeps the canvas under it from being drawn again for every frame; that the band keeps
/// still when the system is asked for less motion; and that the mouse goes through it.
@MainActor
@Suite("AutoMosaicVeil")
struct AutoMosaicVeilTests {
    private let half = AutoMosaicVeilView.bandWidth / 2

    private func veil(
        dim: AutoMosaicVeilDim = .none, width: CGFloat = 800, height: CGFloat = 500
    ) -> AutoMosaicVeilView {
        let veil = AutoMosaicVeilView(
            dim: dim, frame: CGRect(x: 0, y: 0, width: width, height: height))
        veil.layoutSubtreeIfNeeded()
        return veil
    }

    private func sweep(of veil: AutoMosaicVeilView) -> CABasicAnimation? {
        veil.band.animation(forKey: AutoMosaicVeilView.sweepKey) as? CABasicAnimation
    }

    @Test(
        "the wash is white, and faint, whatever the dimming",
        arguments: [AutoMosaicVeilDim.none, AutoMosaicVeilDim(amount: 0.2)])
    func wash(dim: AutoMosaicVeilDim) throws {
        let veil = veil(dim: dim)
        let cgColor = try #require(veil.layer?.backgroundColor)
        let color = try #require(NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB))
        #expect(abs(color.redComponent - 1) < 0.001)
        #expect(abs(color.greenComponent - 1) < 0.001)
        #expect(abs(color.blueComponent - 1) < 0.001)
        #expect(abs(color.alphaComponent - 0.10) < 0.001)
        #expect(AutoMosaicVeilView.washAlpha == 0.10)
    }

    @Test(
        "the band is white, from nothing to its strength and back to nothing, whatever the dimming",
        arguments: [AutoMosaicVeilDim.none, AutoMosaicVeilDim(amount: 0.2)])
    func bandColors(dim: AutoMosaicVeilDim) throws {
        let colors = try #require(veil(dim: dim).band.colors as? [CGColor])

        #expect(colors.map(\.alpha) == [0, 0.30, 0])
        #expect(AutoMosaicVeilView.bandAlpha == 0.30)
        for color in colors {
            #expect(color.components?.first == 1)
        }
    }

    @Test(
        "the dimming is a layer of black as strong as the dim says, on the wash and under the band",
        arguments: [0.0, 0.1, 0.2])
    func dimLayer(amount: Double) throws {
        let veil = veil(dim: AutoMosaicVeilDim(amount: CGFloat(amount)))
        let cgColor = try #require(veil.dimLayer.backgroundColor)
        let color = try #require(NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB))

        #expect(veil.dim.amount == CGFloat(amount))
        #expect(abs(color.redComponent) < 0.001)
        #expect(abs(color.greenComponent) < 0.001)
        #expect(abs(color.blueComponent) < 0.001)
        #expect(abs(color.alphaComponent - CGFloat(amount)) < 0.001)
        #expect(veil.layer?.sublayers == [veil.dimLayer, veil.band])
        #expect(veil.dimLayer.frame == veil.bounds)
    }

    /// What the veil does to a picture of one gray, `level` (0 to 1): the levels of a channel (of
    /// 255) where there is only the wash and the dimming, and in the middle of the band. The veil
    /// is drawn as it is in the layer tree, with the band where it stands at the start of its way.
    private func levels(of veil: AutoMosaicVeilView, over level: CGFloat) throws -> (
        picture: Int, ground: Int, band: Int
    ) {
        veil.startSweeping(reduceMotion: false)
        let layer = try #require(veil.layer)
        let width = Int(veil.bounds.width)
        let height = Int(veil.bounds.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.setFillColor(gray: level, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            layer.render(in: context)
            return true
        }
        try #require(drawn)

        let row = height / 2
        func levelAt(column: Int) -> Int { Int(pixels[(row * width + column) * 4]) }
        let middleOfBand = Int(AutoMosaicVeilView.bandWidth) / 2
        let beyondBand = Int(AutoMosaicVeilView.bandWidth) * 3 / 2
        return (
            picture: Int((level * 255).rounded()), ground: levelAt(column: beyondBand),
            band: levelAt(column: middleOfBand)
        )
    }

    @Test(
        "the band stands out over a picture of any lightness when the picture is dimmed as it calls for",
        arguments: [0.0, 0.2, 0.5, 0.8, 0.9, 0.95, 1.0])
    func seen(level: Double) throws {
        let dim = AutoMosaicVeilDim(amount: AutoMosaicVeilDim.amount(forLightness: CGFloat(level)))
        let (_, ground, band) = try levels(
            of: veil(dim: dim, width: 400, height: 40), over: CGFloat(level))

        #expect(
            band - ground >= 14, "the band stands \(band - ground) of 255 levels above the rest")
    }

    @Test(
        "over a white picture that is not dimmed the veil is not seen: this is why there is a dim")
    func unseenOverWhiteWithoutTheDim() throws {
        let (picture, ground, band) = try levels(
            of: veil(dim: .none, width: 400, height: 40), over: 1)

        #expect(abs(ground - picture) <= 2, "the wash changes the picture by \(ground - picture)")
        #expect(abs(band - ground) <= 2, "the band stands \(band - ground) levels above the rest")
    }

    @Test("over a white picture the veil dims it, by the dim, and the wash does not lift it")
    func dimsALightPicture() throws {
        let (picture, ground, _) = try levels(
            of: veil(dim: AutoMosaicVeilDim(amount: 0.2), width: 400, height: 40), over: 1)

        // White with the wash is white; dimmed by a fifth it is four fifths of 255.
        #expect(picture == 255)
        #expect(abs(ground - 204) <= 2, "the picture is at \(ground) of 255")
    }

    @Test("over a dark picture the veil lifts it, which is the white wash, and does not dim it")
    func liftsADarkPicture() throws {
        let (picture, ground, band) = try levels(
            of: veil(dim: .none, width: 400, height: 40), over: 0.1)

        #expect(ground - picture >= 20, "the wash lifts the picture by \(ground - picture)")
        #expect(band - ground >= 50, "the band stands \(band - ground) levels above the rest")
    }

    @Test(
        "the band sweeps from out of sight on the left to out of sight on the right, 1.6 s a time")
    func sweepsAcross() throws {
        let veil = veil(width: 800)
        veil.startSweeping(reduceMotion: false)

        let sweep = try #require(sweep(of: veil))
        #expect(sweep.keyPath == "position.x")
        #expect(sweep.duration == 1.6)
        #expect(sweep.repeatCount == .infinity)
        #expect(sweep.fromValue as? CGFloat == -half)
        #expect(sweep.toValue as? CGFloat == 800 + half)
        #expect(!veil.band.isHidden)
        #expect(veil.isSweeping)
    }

    @Test("the band is a layer of its own inside the veil, so the sweep draws nothing again")
    func bandIsALayerOfItsOwn() {
        let veil = veil()
        #expect(veil.band.superlayer === veil.layer)
        #expect(veil.layer?.masksToBounds == true)
    }

    @Test(
        "with less motion asked for, the band is not there and does not move; the wash and the dimming stay"
    )
    func lessMotion() {
        let veil = veil(dim: AutoMosaicVeilDim(amount: 0.2))
        veil.startSweeping(reduceMotion: true)

        #expect(sweep(of: veil) == nil)
        #expect(veil.band.isHidden)
        #expect(!veil.isSweeping)
        #expect(veil.layer?.backgroundColor != nil)
        #expect(!veil.dimLayer.isHidden)
        #expect(veil.dimLayer.backgroundColor != nil)
    }

    @Test("stopping takes the band away, and leaves the wash and the dimming to fade with the veil")
    func stopping() {
        let veil = veil(dim: AutoMosaicVeilDim(amount: 0.2))
        veil.startSweeping(reduceMotion: false)
        veil.stopSweeping()

        #expect(sweep(of: veil) == nil)
        #expect(veil.band.isHidden)
        #expect(!veil.isSweeping)
        #expect(!veil.dimLayer.isHidden)
    }

    @Test("a veil that is made larger while it sweeps goes on, across the new width")
    func resizing() throws {
        let veil = veil(width: 800)
        veil.startSweeping(reduceMotion: false)

        veil.setFrameSize(CGSize(width: 1_200, height: 500))
        veil.layoutSubtreeIfNeeded()

        let sweep = try #require(sweep(of: veil))
        #expect(sweep.toValue as? CGFloat == 1_200 + half)
        #expect(veil.isSweeping)
    }

    @Test("the dimming is as large as the veil, and goes on being so when the veil is resized")
    func dimmingFollowsTheSize() {
        let veil = veil(dim: AutoMosaicVeilDim(amount: 0.2), width: 800, height: 500)
        #expect(veil.dimLayer.frame == CGRect(x: 0, y: 0, width: 800, height: 500))

        veil.setFrameSize(CGSize(width: 1_200, height: 900))
        veil.layoutSubtreeIfNeeded()

        #expect(veil.dimLayer.frame == CGRect(x: 0, y: 0, width: 1_200, height: 900))
    }

    @Test("a veil that was not started does not sweep when it gets its size")
    func sizeAloneStartsNothing() {
        let veil = veil(width: 800)
        veil.setFrameSize(CGSize(width: 1_200, height: 500))
        veil.layoutSubtreeIfNeeded()

        #expect(sweep(of: veil) == nil)
        #expect(veil.band.isHidden)
    }

    @Test("the band is as high as the veil, and as wide as it says")
    func bandSize() {
        let veil = veil(width: 800, height: 500)
        #expect(veil.band.bounds.height == 500)
        #expect(veil.band.bounds.width == AutoMosaicVeilView.bandWidth)
    }

    @Test("the mouse goes through: nothing in the veil is hit, wherever the pointer is")
    func mouseGoesThrough() {
        let parent = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 500))
        let veil = veil()
        parent.addSubview(veil)
        for point in [
            CGPoint(x: 1, y: 1), CGPoint(x: 400, y: 250), CGPoint(x: 799, y: 499),
            CGPoint(x: 10, y: 490),
        ] {
            #expect(veil.hitTest(point) == nil, "\(point)")
        }
    }

    @Test("the veil is nothing for VoiceOver")
    func notForVoiceOver() {
        #expect(!veil().isAccessibilityElement())
    }
}
