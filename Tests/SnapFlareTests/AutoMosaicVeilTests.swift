import AppKit
import QuartzCore
import Testing

@testable import SnapFlare

/// The veil over the picture while the automatic mosaic detects (F-103): a faint wash with a band
/// that sweeps across it, white over a dark picture and black over a light one. How it moves and
/// how it looks are for its Previews and for L4. What is tested here is what it does: that it is
/// seen over the picture that its tone is for, which is the reason for the two tones; that the
/// band is one animation of a layer of its own, which is what keeps the canvas under it from being
/// drawn again for every frame; that the band keeps still when the system is asked for less
/// motion; and that the mouse goes through it.
@MainActor
@Suite("AutoMosaicVeil")
struct AutoMosaicVeilTests {
    private let half = AutoMosaicVeilView.bandWidth / 2

    private func veil(
        tone: AutoMosaicVeilTone = .white, width: CGFloat = 800, height: CGFloat = 500
    ) -> AutoMosaicVeilView {
        let veil = AutoMosaicVeilView(
            tone: tone, frame: CGRect(x: 0, y: 0, width: width, height: height))
        veil.layoutSubtreeIfNeeded()
        return veil
    }

    private func sweep(of veil: AutoMosaicVeilView) -> CABasicAnimation? {
        veil.band.animation(forKey: AutoMosaicVeilView.sweepKey) as? CABasicAnimation
    }

    @Test(
        "the wash has the color of the tone, and is faint",
        arguments: [AutoMosaicVeilTone.white, .black])
    func wash(tone: AutoMosaicVeilTone) throws {
        let veil = veil(tone: tone)
        let cgColor = try #require(veil.layer?.backgroundColor)
        let color = try #require(NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB))
        #expect(abs(color.redComponent - tone.gray) < 0.001)
        #expect(abs(color.greenComponent - tone.gray) < 0.001)
        #expect(abs(color.blueComponent - tone.gray) < 0.001)
        #expect(abs(color.alphaComponent - tone.washAlpha) < 0.001)
    }

    @Test(
        "the band has the color of the tone, from nothing to its strength and back to nothing",
        arguments: [AutoMosaicVeilTone.white, .black])
    func bandColors(tone: AutoMosaicVeilTone) throws {
        let colors = try #require(veil(tone: tone).band.colors as? [CGColor])

        #expect(colors.map(\.alpha) == [0, tone.bandAlpha, 0])
        for color in colors {
            #expect(color.components?.first == tone.gray)
        }
    }

    /// What the veil does to a picture of one gray, `level`, in levels of a channel (of 255): how
    /// much it changes it where there is only the wash, and in the middle of the band. The veil is
    /// drawn as it is in the layer tree, with the band where it stands at the start of its way.
    private func changes(of veil: AutoMosaicVeilView, over level: CGFloat) throws -> (
        wash: Int, band: Int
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
        let before = Int((level * 255).rounded())
        let middleOfBand = Int(AutoMosaicVeilView.bandWidth) / 2
        let beyondBand = Int(AutoMosaicVeilView.bandWidth) * 3 / 2
        return (
            wash: abs(levelAt(column: beyondBand) - before),
            band: abs(levelAt(column: middleOfBand) - before)
        )
    }

    @Test(
        "over the picture that its tone is for the veil is seen, and over one of its own color it is not",
        arguments: [
            (AutoMosaicVeilTone.white, 0.0, true), (.black, 1.0, true),
            (.white, 1.0, false), (.black, 0.0, false),
        ])
    func seen(tone: AutoMosaicVeilTone, level: Double, isSeen: Bool) throws {
        let (wash, band) = try changes(
            of: veil(tone: tone, width: 400, height: 40), over: CGFloat(level))

        if isSeen {
            #expect(wash >= 15, "the wash changes the picture by \(wash) of 255 levels")
            #expect(band >= 50, "the band changes the picture by \(band) of 255 levels")
        } else {
            #expect(wash <= 2, "the wash changes the picture by \(wash) of 255 levels")
            #expect(band <= 2, "the band changes the picture by \(band) of 255 levels")
        }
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

    @Test("with less motion asked for, the band is not there and does not move; the wash stays")
    func lessMotion() {
        let veil = veil()
        veil.startSweeping(reduceMotion: true)

        #expect(sweep(of: veil) == nil)
        #expect(veil.band.isHidden)
        #expect(!veil.isSweeping)
        #expect(veil.layer?.backgroundColor != nil)
    }

    @Test("stopping takes the band away")
    func stopping() {
        let veil = veil()
        veil.startSweeping(reduceMotion: false)
        veil.stopSweeping()

        #expect(sweep(of: veil) == nil)
        #expect(veil.band.isHidden)
        #expect(!veil.isSweeping)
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
