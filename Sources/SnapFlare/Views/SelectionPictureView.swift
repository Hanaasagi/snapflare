import AppKit
import SwiftUI

/// What the overlay of one display looks like: the frozen picture of the screen, dimmed, with the
/// highlighted part lit and outlined and a label next to it or in it (F-001, F-002).
///
/// It is built of Core Animation layers, and a new `scene` only moves them. Drawing the same with
/// SwiftUI cost 7–8 ms for each change in the probe, against 0.15 ms here, which drops frames in
/// a fast drag (ADR-017).
///
/// A window that is edited in place has its own picture, which is shown over the frozen screen,
/// under the dimming (`showInset`): the screen is as it was, the window is whole on top of it.
///
/// It is the picture and nothing else: the mouse is the business of `SelectionEventView`, laid
/// over it. It is drawn on top of a picture of the screen, so it does not follow the appearance of
/// the system: the same dimming and the same dark label over a light and a dark desktop.
///
/// Every layer is laid out in the coordinates of the display, which has its origin at the bottom
/// left like the rectangles of a `SelectionScene`.
@MainActor
final class SelectionPictureView: NSView {
    /// How much black goes over what is not selected.
    static let dimOpacity: CGFloat = 0.35
    static let windowOutlineWidth: CGFloat = 3
    static let windowCornerRadius: CGFloat = 10
    /// The white line round a region, outside it.
    static let regionOutlineWidth: CGFloat = 1
    /// How much black the dark line has that goes outside the white one (M10.7): a white line
    /// alone is lost on a white window.
    static let regionKeylineOpacity: CGFloat = 0.42
    /// The same with Increase Contrast on, where both lines are twice as wide.
    static let regionKeylineContrastOpacity: CGFloat = 0.8
    static let labelFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    /// The room between the text of a label and the edge of its box.
    static let labelPadding = CGSize(width: 6, height: 3)
    static let labelCornerRadius: CGFloat = 4
    static let labelBackgroundOpacity: CGFloat = 0.6

    /// What to show. Setting what is shown already changes nothing.
    var scene = SelectionScene() {
        didSet {
            if scene != oldValue { update() }
        }
    }

    /// The text of the label that is shown, or nil when there is none.
    private(set) var labelText: String?
    /// Where the label is, in the coordinates of the display, or nil when there is none.
    private(set) var labelFrame: CGRect?
    /// Where the picture of a window is shown, in the coordinates of the display, or nil when
    /// none is.
    private(set) var insetFrame: CGRect?

    private let size: CGSize
    private let scale: CGFloat
    private let locale: Locale
    private let increasesContrast: Bool
    /// The frozen display image — used for sampling pixel brightness under the window label.
    private let frozenImage: CGImage

    private let root = CALayer()
    private let pictureLayer = CALayer()
    /// The picture of a window that is edited in place, over the frozen screen.
    private let insetLayer = CALayer()
    /// Up to four strips round the highlight, or one for the whole display.
    private let dimLayers = (0..<4).map { _ in CALayer() }
    /// The four corners of a highlighted window, which the strips leave lit because they are
    /// square: this dims what lies outside the rounded outline.
    private let cornerDim = CAShapeLayer()
    /// The dark line outside the white one round a region.
    private let keyline = CALayer()
    private let outline = CALayer()
    private let labelBox = CALayer()
    private let labelLayer = CATextLayer()

    /// - Parameters:
    ///   - picture: The frozen screen, at `scale` pixels per point.
    ///   - size: The size of the display in points.
    ///   - locale: The language of the labels.
    ///   - increasesContrast: Whether Increase Contrast is on in the settings of the system: the
    ///     lines round a region are twice as wide and the dark one is stronger. A test says it,
    ///     so that it does not depend on the machine.
    init(
        picture: CGImage, size: CGSize, scale: CGFloat, locale: Locale = .current,
        increasesContrast: Bool = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    ) {
        self.size = size
        self.scale = scale
        self.locale = locale
        self.increasesContrast = increasesContrast
        self.frozenImage = picture
        super.init(frame: CGRect(origin: .zero, size: size))
        buildLayers(picture: picture)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The picture takes no mouse events: the view over it does.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: - Layers

    private func buildLayers(picture: CGImage) {
        root.frame = CGRect(origin: .zero, size: size)
        root.masksToBounds = true
        // The layer tree is the view's own, so that nothing but this class lays it out.
        layer = root
        wantsLayer = true

        pictureLayer.contents = picture
        pictureLayer.contentsScale = scale
        pictureLayer.contentsGravity = .resize
        pictureLayer.frame = root.bounds
        root.addSublayer(pictureLayer)

        insetLayer.contentsScale = scale
        insetLayer.contentsGravity = .resize
        insetLayer.minificationFilter = .trilinear
        root.addSublayer(insetLayer)

        let dimColor = NSColor.black.withAlphaComponent(Self.dimOpacity).cgColor
        for dim in dimLayers {
            dim.backgroundColor = dimColor
            root.addSublayer(dim)
        }
        cornerDim.fillColor = dimColor
        cornerDim.fillRule = .evenOdd
        root.addSublayer(cornerDim)

        root.addSublayer(keyline)
        root.addSublayer(outline)

        // Background and text color are set adaptively in showLabel(); set defaults here.
        labelBox.backgroundColor =
            NSColor.black.withAlphaComponent(Self.labelBackgroundOpacity).cgColor
        labelBox.cornerRadius = Self.labelCornerRadius
        labelLayer.contentsScale = scale
        labelLayer.isWrapped = false
        labelLayer.truncationMode = .none
        labelBox.addSublayer(labelLayer)
        root.addSublayer(labelBox)
    }

    // MARK: - The picture of a window

    /// Shows `picture`, the picture of a window that is edited in place, over the frozen screen at
    /// `frame`, in the coordinates of the display; or takes it away when `picture` is nil. It is
    /// as large on the screen as `frame` is, however many pixels it has. The dimming is over it,
    /// so the part of it that is not selected is dimmed as what is round it is.
    func showInset(_ picture: CGImage?, in frame: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // A layer with no picture draws nothing, so taking the picture away is all it takes.
        insetLayer.contents = picture
        insetLayer.frame = frame
        insetFrame = picture == nil ? nil : frame
    }

    // MARK: - Update

    private func update() {
        // Nothing here is animated: the picture follows the mouse.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let bounds = CGRect(origin: .zero, size: size)
        let lit = scene.highlight.map { $0.rect.intersection(bounds) }.flatMap {
            $0.isNull || $0.width <= 0 || $0.height <= 0 ? nil : $0
        }
        layOutDim(in: bounds, excluding: lit)
        guard let highlight = scene.highlight, let lit else {
            cornerDim.isHidden = true
            keyline.isHidden = true
            outline.isHidden = true
            hideLabel()
            return
        }
        draw(highlight.kind, around: lit)
        showLabel(highlight.label, kind: highlight.kind, over: lit, in: bounds)
    }

    private func layOutDim(in bounds: CGRect, excluding hole: CGRect?) {
        let strips = SelectionGeometry.dimRects(in: bounds, excluding: hole)
        for (index, layer) in dimLayers.enumerated() {
            if index < strips.count {
                layer.frame = strips[index]
                layer.isHidden = false
            } else {
                layer.isHidden = true
            }
        }
    }

    private func draw(_ kind: SelectionScene.Highlight.Kind, around lit: CGRect) {
        outline.isHidden = false
        switch kind {
        case .region:
            cornerDim.isHidden = true
            // The line goes round the selection, outside it, so that it covers no pixel that is
            // captured, and a dark one goes round that, so that it shows on a white picture.
            let width = Self.regionOutlineWidth * (increasesContrast ? 2 : 1)
            outline.frame = lit.insetBy(dx: -width, dy: -width)
            outline.borderWidth = width
            outline.borderColor = NSColor.white.cgColor
            outline.cornerRadius = 0
            keyline.isHidden = false
            keyline.frame = lit.insetBy(dx: -2 * width, dy: -2 * width)
            keyline.borderWidth = width
            keyline.borderColor =
                NSColor.black.withAlphaComponent(
                    increasesContrast
                        ? Self.regionKeylineContrastOpacity : Self.regionKeylineOpacity
                ).cgColor
        case .window:
            keyline.isHidden = true
            // A window smaller than two radii gets a rounder corner instead of an error.
            let radius = min(Self.windowCornerRadius, lit.width / 2, lit.height / 2)
            let local = CGRect(origin: .zero, size: lit.size)
            let corners = CGMutablePath()
            corners.addRect(local)
            corners.addRoundedRect(in: local, cornerWidth: radius, cornerHeight: radius)
            cornerDim.frame = lit
            cornerDim.path = corners
            cornerDim.isHidden = false
            outline.frame = lit
            outline.borderWidth = Self.windowOutlineWidth
            outline.borderColor = NSColor.systemBlue.cgColor
            outline.cornerRadius = radius
        }
    }

    // MARK: - Label

    private func showLabel(
        _ label: SelectionScene.Highlight.Label?, kind: SelectionScene.Highlight.Kind,
        over lit: CGRect, in bounds: CGRect
    ) {
        guard let label else {
            hideLabel()
            return
        }
        let text: String
        switch label {
        case .size(let size):
            text = SelectionText.sizeLabel(for: size, locale: locale)
        case .window(let app, let size):
            text = SelectionText.windowLabel(app: app, size: size, locale: locale)
        }
        let boxSize = labelBoxSize(for: text)
        let placed =
            switch kind {
            case .region: SelectionGeometry.labelFrame(for: lit, labelSize: boxSize, in: bounds)
            case .window:
                SelectionGeometry.topLeftWindowLabelFrame(
                    in: lit, labelSize: boxSize, display: bounds)
            }
        let frame = snapped(placed)

        // Window labels adapt to the brightness of the pixels behind them so they always read
        // clearly, even on a pure-black or pure-white window (user request F-021).
        // Region size labels always use the same dark style (the selection is lit, so the label
        // lands on dimmed — typically dark — desktop content).
        let bgColor: NSColor
        let textColor: NSColor
        if case .window = kind {
            let luminance = sampleLuminance(at: frame)
            // Dark window → light label; light window → dark label.
            if luminance <= 0.5 {
                // Dark area under label: bright card so it pops out.
                bgColor = .white.withAlphaComponent(0.88)
                textColor = NSColor(white: 0.1, alpha: 1)
            } else {
                // Light area under label: dark card as before.
                bgColor = .black.withAlphaComponent(Self.labelBackgroundOpacity)
                textColor = .white
            }
        } else {
            // Region label: always dark background, white text.
            bgColor = .black.withAlphaComponent(Self.labelBackgroundOpacity)
            textColor = .white
        }

        let textSize = CGSize(
            width: boxSize.width - 2 * Self.labelPadding.width,
            height: boxSize.height - 2 * Self.labelPadding.height)
        let attributed = NSAttributedString(
            string: text, attributes: [.font: Self.labelFont, .foregroundColor: textColor])

        labelBox.frame = frame
        labelBox.backgroundColor = bgColor.cgColor
        labelBox.isHidden = false
        labelLayer.frame = CGRect(
            origin: CGPoint(x: Self.labelPadding.width, y: Self.labelPadding.height),
            size: textSize)
        labelLayer.string = attributed
        labelText = text
        labelFrame = frame
    }

    private func hideLabel() {
        labelBox.isHidden = true
        labelText = nil
        labelFrame = nil
    }

    /// Returns the box size for a label with the given `text`.
    private func labelBoxSize(for text: String) -> CGSize {
        let measured = NSAttributedString(
            string: text,
            attributes: [.font: Self.labelFont, .foregroundColor: NSColor.white]
        ).size()
        let textSize = CGSize(
            width: measured.width.rounded(.up), height: measured.height.rounded(.up))
        return CGSize(
            width: textSize.width + 2 * Self.labelPadding.width,
            height: textSize.height + 2 * Self.labelPadding.height)
    }

    /// Samples the average relative luminance (0…1) of the frozen display pixels at `rect`
    /// (AppKit y-up view coordinates). Returns 0.5 on failure (neutral, keeps current style).
    private func sampleLuminance(at rect: CGRect) -> CGFloat {
        // Convert AppKit y-up rect to image y-down crop rect.
        let sc = scale
        let imgX = max(0, rect.minX * sc)
        let imgY = max(0, (size.height - rect.maxY) * sc)
        let imgW = max(1, rect.width * sc)
        let imgH = max(1, rect.height * sc)
        let cropRect = CGRect(x: imgX, y: imgY, width: imgW, height: imgH)
        guard
            let region = frozenImage.cropping(to: cropRect),
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return 0.5 }
        ctx.draw(region, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = ctx.data else { return 0.5 }
        let p = data.assumingMemoryBound(to: UInt8.self)
        let r = CGFloat(p[0]) / 255
        let g = CGFloat(p[1]) / 255
        let b = CGFloat(p[2]) / 255
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    /// `rect` with its origin on a device pixel, so that the text is not blurred.
    private func snapped(_ rect: CGRect) -> CGRect {
        CGRect(
            x: (rect.minX * scale).rounded() / scale, y: (rect.minY * scale).rounded() / scale,
            width: rect.width, height: rect.height)
    }
}

// MARK: - Previews

/// A made-up desktop for the previews: a menu bar and two windows over a gradient, in a light and
/// a dark version. Nothing here comes from the screen.
enum PreviewDesktop {
    static func image(size: CGSize, scale: CGFloat, dark: Bool) -> CGImage {
        let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: scale, y: scale)
        let colors: [CGColor] =
            dark
            ? [
                CGColor(red: 0.08, green: 0.1, blue: 0.2, alpha: 1),
                CGColor(red: 0.22, green: 0.1, blue: 0.28, alpha: 1),
            ]
            : [
                CGColor(red: 0.75, green: 0.85, blue: 0.98, alpha: 1),
                CGColor(red: 0.95, green: 0.82, blue: 0.93, alpha: 1),
            ]
        context.drawLinearGradient(
            CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray,
                locations: [0, 1])!,
            start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
        let window = dark ? CGColor(gray: 0.17, alpha: 1) : CGColor(gray: 0.98, alpha: 1)
        let titleBar = dark ? CGColor(gray: 0.24, alpha: 1) : CGColor(gray: 0.88, alpha: 1)
        let text = dark ? CGColor(gray: 0.5, alpha: 1) : CGColor(gray: 0.65, alpha: 1)
        let w = size.width
        let h = size.height
        for frame in [
            CGRect(x: w * 0.06, y: h * 0.18, width: w * 0.56, height: h * 0.62),
            CGRect(x: w * 0.42, y: h * 0.08, width: w * 0.5, height: h * 0.5),
        ] {
            context.setFillColor(window)
            context.fill(frame)
            context.setFillColor(titleBar)
            context.fill(CGRect(x: frame.minX, y: frame.maxY - 22, width: frame.width, height: 22))
            context.setFillColor(text)
            for line in 0..<6 {
                context.fill(
                    CGRect(
                        x: frame.minX + 14, y: frame.maxY - 46 - CGFloat(line) * 16,
                        width: frame.width * (line.isMultiple(of: 2) ? 0.7 : 0.45), height: 6))
            }
        }
        context.setFillColor(
            dark ? CGColor(gray: 0, alpha: 0.5) : CGColor(gray: 1, alpha: 0.65))
        context.fill(CGRect(x: 0, y: h - 24, width: w, height: 24))
        return context.makeImage()!
    }
}

/// One picture of the overlay in a preview.
private struct PicturePreview: NSViewRepresentable {
    static let size = CGSize(width: 420, height: 270)

    let dark: Bool
    let scene: SelectionScene
    var locale = Locale(identifier: "en_US")
    /// Whether the lines are as they are with Increase Contrast on, which a preview cannot ask
    /// the system for.
    var increasesContrast = false

    func makeNSView(context: Context) -> SelectionPictureView {
        let view = SelectionPictureView(
            picture: PreviewDesktop.image(size: Self.size, scale: 2, dark: dark),
            size: Self.size, scale: 2, locale: locale, increasesContrast: increasesContrast)
        view.scene = scene
        return view
    }

    func updateNSView(_ view: SelectionPictureView, context: Context) {
        view.scene = scene
    }
}

/// The same scene over a light and over a dark desktop.
private struct PicturePair: View {
    let scene: SelectionScene
    var locale = Locale(identifier: "en_US")
    var increasesContrast = false

    var body: some View {
        HStack(spacing: 12) {
            ForEach([false, true], id: \.self) { dark in
                PicturePreview(
                    dark: dark, scene: scene, locale: locale, increasesContrast: increasesContrast
                )
                .frame(width: PicturePreview.size.width, height: PicturePreview.size.height)
            }
        }
        .padding(12)
    }
}

private func regionScene(_ rect: CGRect, label: CGSize? = nil) -> SelectionScene {
    SelectionScene(highlight: .init(kind: .region, rect: rect, label: .size(label ?? rect.size)))
}

private func windowScene(
    _ rect: CGRect, app: String = "Finder", size: CGSize = CGSize(width: 1186, height: 527)
) -> SelectionScene {
    SelectionScene(
        highlight: .init(kind: .window, rect: rect, label: .window(app: app, size: size)))
}

#Preview("Region: nothing selected yet") {
    PicturePair(scene: SelectionScene())
}

#Preview("Region: a selection") {
    PicturePair(scene: regionScene(CGRect(x: 90, y: 80, width: 240, height: 120)))
}

#Preview("Region: Increase Contrast, the white line and the dark one are two points each") {
    PicturePair(
        scene: regionScene(CGRect(x: 90, y: 80, width: 240, height: 120)),
        increasesContrast: true)
}

#Preview("Region: near the top, label below") {
    PicturePair(scene: regionScene(CGRect(x: 60, y: 150, width: 260, height: 112)))
}

#Preview("Region: nearly all of it, label inside") {
    PicturePair(scene: regionScene(CGRect(x: 4, y: 6, width: 412, height: 258)))
}

#Preview("Region: narrow, label wider than the selection") {
    PicturePair(scene: regionScene(CGRect(x: 200, y: 60, width: 12, height: 150)))
}

#Preview("Region: half points, rounded in the label") {
    PicturePair(
        scene: regionScene(CGRect(x: 90.5, y: 80.5, width: 240.5, height: 120.5)))
}

#Preview("Window: none under the mouse") {
    PicturePair(scene: SelectionScene())
}

#Preview("Window: highlighted") {
    PicturePair(scene: windowScene(CGRect(x: 70, y: 50, width: 230, height: 170)))
}

#Preview("Window: at the edge of the display, partly outside") {
    PicturePair(scene: windowScene(CGRect(x: 300, y: 100, width: 120, height: 170)))
}

#Preview("Window: small, label wider than the window") {
    PicturePair(scene: windowScene(CGRect(x: 180, y: 110, width: 50, height: 40)))
}

#Preview("Window: long app name") {
    PicturePair(
        scene: windowScene(
            CGRect(x: 70, y: 50, width: 230, height: 170),
            app: "An Application With A Name That Goes On And On"))
}

#Preview("Window: nearly all of it") {
    PicturePair(scene: windowScene(CGRect(x: 2, y: 0, width: 416, height: 246)))
}

#Preview("Window: Simplified Chinese") {
    PicturePair(
        scene: windowScene(CGRect(x: 70, y: 50, width: 230, height: 170), app: "访达"),
        locale: Locale(identifier: "zh-Hans"))
}
