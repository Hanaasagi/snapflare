import AppKit
import SwiftUI

/// The veil over the picture while the automatic mosaic detects (F-103): a faint white wash with a
/// soft white band that sweeps across it from left to right, over and over, as a page that is
/// still loading shows that it is on its way. It is white over every picture; over a light one,
/// where white is not seen, the picture is dimmed a little as well, which is what `dim` says.
///
/// The band is a layer of its own and its sweep is one animation of that layer, which the render
/// server runs: neither the canvas under the veil nor the veil itself is drawn again for a frame.
/// The mouse goes through it and VoiceOver does not see it; what it means is said by the capsule
/// on top of it.
final class AutoMosaicVeilView: NSView {
    /// How wide the band is.
    static let bandWidth: CGFloat = 200
    /// How long one pass of the band takes.
    static let sweepDuration: CFTimeInterval = 1.6
    /// The key of the animation of the band.
    static let sweepKey = "sweep"
    /// How strong the white wash over the whole picture is, and how strong the band is at its
    /// strongest. The dimming is worked out from them, so they are not tied to the main actor.
    nonisolated static let washAlpha: CGFloat = 0.10
    nonisolated static let bandAlpha: CGFloat = 0.30

    /// How much the picture is dimmed under the veil.
    let dim: AutoMosaicVeilDim

    /// The black that dims the picture: on the wash, under the band.
    let dimLayer = CALayer()

    /// The band.
    let band = CAGradientLayer()

    /// Whether the band is on its way across: started, not stopped, and allowed to move.
    private(set) var isSweeping = false

    init(dim: AutoMosaicVeilDim, frame: NSRect = .zero) {
        self.dim = dim
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 1, alpha: Self.washAlpha)
        layer?.masksToBounds = true
        dimLayer.backgroundColor = CGColor(gray: 0, alpha: dim.amount)
        layer?.addSublayer(dimLayer)

        // Both ends are white with no strength, so that the band does not pass through gray on
        // its way from nothing to the color.
        let clear = CGColor(gray: 1, alpha: 0)
        band.colors = [clear, CGColor(gray: 1, alpha: Self.bandAlpha), clear]
        band.startPoint = CGPoint(x: 0, y: 0.5)
        band.endPoint = CGPoint(x: 1, y: 0.5)
        band.isHidden = true
        layer?.addSublayer(band)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Lets the band go across. With `reduceMotion`, which is what the system's setting asks for,
    /// there is no band at all, and the wash with the dimming is the veil.
    func startSweeping(reduceMotion: Bool) {
        guard !reduceMotion else {
            stopSweeping()
            return
        }
        isSweeping = true
        band.isHidden = false
        addSweep()
    }

    func stopSweeping() {
        isSweeping = false
        band.removeAnimation(forKey: Self.sweepKey)
        band.isHidden = true
    }

    /// The mouse goes through the veil, wherever it is.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        // The band and the dimming are our own layers: moving them must not animate by itself.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dimLayer.frame = bounds
        band.frame = CGRect(x: 0, y: 0, width: Self.bandWidth, height: bounds.height)
        CATransaction.commit()
        // The way across is as long as the veil is wide, so a veil that was resized sweeps again.
        if isSweeping { addSweep() }
    }

    private func addSweep() {
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = -Self.bandWidth / 2
        sweep.toValue = bounds.width + Self.bandWidth / 2
        sweep.duration = Self.sweepDuration
        sweep.repeatCount = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .linear)
        band.add(sweep, forKey: Self.sweepKey)
    }
}

// MARK: Previews

private struct VeilPicture: NSViewRepresentable {
    let dim: AutoMosaicVeilDim
    var reduceMotion = false

    func makeNSView(context: Context) -> AutoMosaicVeilView {
        let veil = AutoMosaicVeilView(dim: dim)
        veil.startSweeping(reduceMotion: reduceMotion)
        return veil
    }

    func updateNSView(_ veil: AutoMosaicVeilView, context: Context) {}
}

/// The veil over the sample page, as it is over the picture in the editor: with the dimming that
/// the picture gets in the editor.
private struct VeilOverPage: View {
    var reduceMotion = false
    var dark = false

    var body: some View {
        let shot = PreviewPage.shot(dark: dark)
        ZStack {
            Image(decorative: shot.image, scale: 1)
            VeilPicture(dim: AutoMosaicVeilDim(picture: shot.image), reduceMotion: reduceMotion)
        }
        .frame(width: PreviewPage.width, height: PreviewPage.height)
    }
}

#Preview("Veil: over a page, the band sweeping") {
    VeilOverPage()
}

#Preview("Veil: over a dark page") {
    VeilOverPage(dark: true)
}

#Preview("Veil: less motion, the wash alone") {
    VeilOverPage(reduceMotion: true)
}

#Preview("Veil: less motion, over a dark page") {
    VeilOverPage(reduceMotion: true, dark: true)
}
