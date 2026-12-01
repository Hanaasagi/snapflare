import AppKit
import QuartzCore
import Testing

@testable import SnapFlare

/// The veil over the picture while the automatic mosaic detects (F-103): a faint wash with a band
/// of light that sweeps across it. How it looks is for its Previews. What is tested here is what
/// it does: that the band is one animation of a layer of its own, which is what keeps the canvas
/// under it from being drawn again for every frame; that the band keeps still when the system is
/// asked for less motion; and that the mouse goes through it.
@MainActor
@Suite("AutoMosaicVeil")
struct AutoMosaicVeilTests {
    private let half = AutoMosaicVeilView.bandWidth / 2

    private func veil(width: CGFloat = 800, height: CGFloat = 500) -> AutoMosaicVeilView {
        let veil = AutoMosaicVeilView(frame: CGRect(x: 0, y: 0, width: width, height: height))
        veil.layoutSubtreeIfNeeded()
        return veil
    }

    private func sweep(of veil: AutoMosaicVeilView) -> CABasicAnimation? {
        veil.band.animation(forKey: AutoMosaicVeilView.sweepKey) as? CABasicAnimation
    }

    @Test("the wash is white, and faint: a tenth")
    func washIsFaintWhite() throws {
        let veil = veil()
        let cgColor = try #require(veil.layer?.backgroundColor)
        let color = try #require(NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB))
        #expect(color.redComponent == 1)
        #expect(color.greenComponent == 1)
        #expect(color.blueComponent == 1)
        #expect(abs(color.alphaComponent - 0.1) < 0.001)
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
