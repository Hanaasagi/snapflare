import AppKit
import SwiftUI

/// The veil over the picture while the automatic mosaic detects (F-103): a faint wash with a
/// soft band that sweeps across it from left to right, over and over, as a page that is still
/// loading shows that it is on its way. Both are white over a dark picture and black over a light
/// one, which is what `tone` says: a veil is not seen over a picture of its own color.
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

    /// The color of the veil, and with it how strong the wash and the band are.
    let tone: AutoMosaicVeilTone

    /// The band.
    let band = CAGradientLayer()

    /// Whether the band is on its way across: started, not stopped, and allowed to move.
    private(set) var isSweeping = false

    init(tone: AutoMosaicVeilTone, frame: NSRect = .zero) {
        self.tone = tone
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: tone.gray, alpha: tone.washAlpha)
        layer?.masksToBounds = true

        // Both ends are the color of the band with no strength, so that the band does not pass
        // through gray on its way from nothing to the color.
        let clear = CGColor(gray: tone.gray, alpha: 0)
        band.colors = [clear, CGColor(gray: tone.gray, alpha: tone.bandAlpha), clear]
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
    /// there is no band at all, and the wash alone is the veil.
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
        // The band is one of our own layers: moving it must not animate by itself.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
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
    let tone: AutoMosaicVeilTone
    var reduceMotion = false

    func makeNSView(context: Context) -> AutoMosaicVeilView {
        let veil = AutoMosaicVeilView(tone: tone)
        veil.startSweeping(reduceMotion: reduceMotion)
        return veil
    }

    func updateNSView(_ veil: AutoMosaicVeilView, context: Context) {}
}

/// The veil over the sample page, as it is over the picture in the editor: with the tone that the
/// picture gets in the editor.
private struct VeilOverPage: View {
    var reduceMotion = false
    var dark = false

    var body: some View {
        let shot = PreviewPage.shot(dark: dark)
        ZStack {
            Image(decorative: shot.image, scale: 1)
            VeilPicture(tone: AutoMosaicVeilTone(picture: shot.image), reduceMotion: reduceMotion)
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
