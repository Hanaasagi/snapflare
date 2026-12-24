import AppKit
import SwiftUI

/// What a pin looks like: the screenshot, and over it, as a pin is used, the border that shows
/// where the pin ends, the border that breathes for a few seconds when the pin has just appeared
/// where the selection was (F-020), the corner or the edge that lights up where a press would
/// resize it, the button that unpins it, the handle that drags the picture out, the share of the
/// actual size while it is resized, and the badge of a drop that was taken (F-105).
///
/// It only draws. A pin lives in a panel that never becomes key, where SwiftUI's own hover and
/// buttons are not dependable, so the mouse belongs to AppKit (`PinContentView`). The controls are
/// drawn where `PinControls` says they are, so what is drawn and what is hit agree.
struct PinView: View {
    @ObservedObject var picture: PinPicture
    var look = PinLook()

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let shape = RoundedRectangle(
                cornerRadius: PinAppearance.cornerRadius(for: size), style: .continuous)
            ZStack {
                PinPictureView(image: picture.image)
                    .opacity(look.isDragSource ? PinAppearance.sourceOpacity : 1)
                    .animation(
                        .easeOut(duration: PinAppearance.sourceFade), value: look.isDragSource)
                PinBorderLayer(shape: shape, isHovered: look.showsBorder)
                PinZoneLayer(
                    shape: shape, size: size, zone: look.showsZone ? look.zone : nil)
                PinArrivalLayer(shape: shape, arrival: look.arrival)
                PinControlsLayer(size: size, showsControls: look.showsControls)
                PinPercentLayer(
                    size: size, percent: look.percent, heightPercent: look.heightPercent)
                PinDropBadgeLayer(size: size, isShown: look.showsDropBadge)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
        }
    }
}

// MARK: - The border

/// The edge of a pin: a hairline at rest, which only tells the picture from what is behind it,
/// and while the pointer is over the pin a light line with a dark one inside it. One of the two
/// shows on any background, and next to a picture of the same color as the background.
private struct PinBorderLayer: View {
    let shape: RoundedRectangle
    let isHovered: Bool

    var body: some View {
        ZStack {
            shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                .opacity(isHovered ? 0 : 1)
            ZStack {
                shape.strokeBorder(
                    Color.white.opacity(PinAppearance.borderLightOpacity),
                    lineWidth: PinAppearance.borderLightWidth)
                shape.inset(by: PinAppearance.borderLightWidth).strokeBorder(
                    Color.black.opacity(PinAppearance.borderDarkOpacity),
                    lineWidth: PinAppearance.borderDarkWidth)
            }
            .opacity(isHovered ? 1 : 0)
        }
        .animation(
            isHovered
                ? .easeOut(duration: PinAppearance.controlsFadeIn)
                : .easeIn(duration: PinAppearance.controlsFadeOut)
                    .delay(PinAppearance.controlsFadeOutDelay),
            value: isHovered)
    }
}

/// The part of the border where a press would resize the pin, in the accent color: the border
/// itself, as far as the area of the corner or of the edge reaches.
private struct PinZoneLayer: View {
    let shape: RoundedRectangle
    let size: CGSize
    let zone: PinControls.Target?

    var body: some View {
        if let zone,
            let frame = PinControls.zoneFrame(zone, in: CGRect(origin: .zero, size: size))
        {
            shape.strokeBorder(Color.accentColor, lineWidth: PinAppearance.zoneWidth)
                .mask(Path(PinAppearance.flipped(frame, in: size)))
        }
    }
}

// MARK: - The picture

/// The picture of a pin, as the contents of a layer. The layer stretches it to whatever size the
/// pin has, which costs the graphics card a texture lookup per pixel, not a redraw by the app on
/// each step of a resize.
final class PinPictureLayerView: NSView {
    var image: CGImage? {
        didSet {
            if image !== oldValue { layer?.contents = image }
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.magnificationFilter = .linear
        layer?.minificationFilter = .trilinear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let scale = window?.backingScaleFactor { layer?.contentsScale = scale }
    }
}

private struct PinPictureView: NSViewRepresentable {
    let image: CGImage

    func makeNSView(context: Context) -> PinPictureLayerView {
        let view = PinPictureLayerView()
        view.image = image
        return view
    }

    func updateNSView(_ view: PinPictureLayerView, context: Context) {
        view.image = image
    }
}

// MARK: - Controls

extension View {
    /// Puts the view where `frame`, in SwiftUI's coordinates, says it is.
    fileprivate func placed(at frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }
}

/// The unpin button and the drag-out handle, which show while the pointer is on the pin.
private struct PinControlsLayer: View {
    let size: CGSize
    let showsControls: Bool

    var body: some View {
        let bounds = CGRect(origin: .zero, size: size)
        ZStack {
            if let frame = PinControls.dragHandleFrame(in: bounds) {
                PinHandle(isFull: PinControls.mode(for: size) == .full)
                    .placed(at: PinAppearance.flipped(frame, in: size))
            }
            if let frame = PinControls.unpinFrame(in: bounds) {
                PinUnpinButton(diameter: frame.width)
                    .placed(at: PinAppearance.flipped(frame, in: size))
            }
        }
        .opacity(showsControls ? 1 : 0)
        .animation(
            showsControls
                ? .easeOut(duration: PinAppearance.controlsFadeIn)
                : .easeIn(duration: PinAppearance.controlsFadeOut)
                    .delay(PinAppearance.controlsFadeOutDelay),
            value: showsControls)
    }
}

private struct PinUnpinButton: View {
    let diameter: CGFloat

    var body: some View {
        EditorIconView(icon: .cancel, size: PinAppearance.unpinGlyphSize(forDiameter: diameter))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
    }
}

/// What is in the drag-out handle: its icon and its words.
struct PinHandleLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: PinAppearance.dragOutSymbol)
            Text("pin.dragOut", bundle: .snapflare)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
    }
}

private struct PinHandle: View {
    /// Whether there is room for the words, or only for the icon in a circle.
    let isFull: Bool

    var body: some View {
        if isFull {
            PinHandleLabel()
                .frame(
                    width: PinControls.handleSize.width, height: PinControls.handleSize.height
                )
                .background(Capsule().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
        } else {
            Image(systemName: PinAppearance.dragOutSymbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(
                    width: PinControls.compactButtonDiameter,
                    height: PinControls.compactButtonDiameter
                )
                .background(Circle().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
        }
    }
}

// MARK: - Percentage and badge

/// "75%" in the middle of the pin, while it is resized, and "75% × 50%" while its picture is
/// stretched.
private struct PinPercentLayer: View {
    let size: CGSize
    let percent: Int?
    let heightPercent: Int?

    var body: some View {
        ZStack {
            if let percent,
                PinControls.showsPercent(inWidth: size.width, isStretched: heightPercent != nil)
            {
                Text(verbatim: PinAppearance.percentText(width: percent, height: heightPercent))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .animation(.easeOut(duration: PinAppearance.percentFade), value: percent != nil)
    }
}

/// The badge that tells a drop was taken, in the top-left corner: a check mark and words, or only
/// the check mark on a pin without room for the words.
struct PinDropBadge: View {
    let style: PinControls.BadgeStyle
    /// The height of the badge, which is the width of the unpin button beside it.
    let diameter: CGFloat

    var body: some View {
        switch style {
        case .text:
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle.fill")
                Text("pin.badge.dropped", bundle: .snapflare)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: diameter)
            .background(Capsule().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
        case .checkOnly:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(Color.black.opacity(PinAppearance.chromeOpacity)))
        }
    }
}

private struct PinDropBadgeLayer: View {
    let size: CGSize
    let isShown: Bool

    var body: some View {
        if let style = PinControls.droppedBadgeStyle(for: size) {
            // As tall as the unpin button on the other side of the pin.
            let diameter =
                PinControls.mode(for: size) == .full
                ? PinControls.unpinDiameter : PinControls.compactButtonDiameter
            PinDropBadge(style: style, diameter: diameter)
                .padding(PinControls.edgeInset(for: size))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .opacity(isShown ? 1 : 0)
                .animation(.easeOut(duration: PinAppearance.badgeFade), value: isShown)
        }
    }
}

// MARK: - Previews

/// Pictures for the previews that a screenshot of a display does not cover. Nothing here comes
/// from the screen.
private enum PinPreviews {
    /// A screenshot of a window, which has transparent rounded corners of its own: 600 x 450
    /// points at 2x.
    static func window() -> Shot {
        let width = 1200
        let height = 900
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.addPath(
            CGPath(roundedRect: bounds, cornerWidth: 28, cornerHeight: 28, transform: nil))
        context.clip()
        context.setFillColor(CGColor(gray: 0.97, alpha: 1))
        context.fill(bounds)
        context.setFillColor(CGColor(gray: 0.86, alpha: 1))
        context.fill(CGRect(x: 0, y: height - 76, width: width, height: 76))
        for (index, color) in [
            CGColor(red: 1, green: 0.37, blue: 0.34, alpha: 1),
            CGColor(red: 1, green: 0.74, blue: 0.18, alpha: 1),
            CGColor(red: 0.16, green: 0.79, blue: 0.25, alpha: 1),
        ].enumerated() {
            context.setFillColor(color)
            context.fillEllipse(
                in: CGRect(x: 28 + index * 40, y: height - 54, width: 24, height: 24))
        }
        context.setFillColor(CGColor(gray: 0.8, alpha: 1))
        for row in 0..<6 {
            context.fill(
                CGRect(x: 48, y: height - 180 - row * 90, width: 700 + (row % 3) * 120, height: 36))
        }
        return Shot(image: context.makeImage()!, scale: 2)
    }
}

/// A pin as it is on the screen: with the shadow the system gives its window, which is drawn
/// here, and on a stand-in for the desktop.
@MainActor
private func previewPin(_ shot: Shot, size: CGSize, look: PinLook = PinLook()) -> some View {
    PinView(
        picture: PinPicture(
            shot: shot, png: EncodedPNG { nil }, capturedAt: Date(), displaySize: size,
            backingScale: 2),
        look: look
    )
    .frame(width: size.width, height: size.height)
    .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
}

private struct PinPreviewStage<Content: View>: View {
    /// What is behind the pins: a gray, or a color of the picture's own.
    var background = Color.gray.opacity(0.35)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(28)
            .background(background)
    }
}

@MainActor private let previewDisplay = PreviewShots.desktop(width: 1470, height: 956)
private let previewSize = CGSize(width: 605, height: 393)

#Preview("At rest: only the picture") {
    PinPreviewStage { previewPin(previewDisplay, size: previewSize) }
}

#Preview("Hovering: the border and every control") {
    PinPreviewStage {
        previewPin(previewDisplay, size: previewSize, look: PinLook(isHovering: true))
    }
}

#Preview("Hovering: the border, with a picture of the color of what is behind it") {
    HStack(spacing: 0) {
        PinPreviewStage(background: .white) {
            VStack(spacing: 24) {
                previewPin(PreviewShots.plain(1), size: CGSize(width: 300, height: 200))
                previewPin(
                    PreviewShots.plain(1), size: CGSize(width: 300, height: 200),
                    look: PinLook(isHovering: true))
            }
        }
        PinPreviewStage(background: .black) {
            VStack(spacing: 24) {
                previewPin(PreviewShots.plain(0), size: CGSize(width: 300, height: 200))
                previewPin(
                    PreviewShots.plain(0), size: CGSize(width: 300, height: 200),
                    look: PinLook(isHovering: true))
            }
        }
    }
}

/// A pin with the breathing border at `strength`, as it is at one moment of a breath.
@MainActor
private func previewArrival(_ shot: Shot, size: CGSize, strength: Double) -> some View {
    let shape = RoundedRectangle(
        cornerRadius: PinAppearance.cornerRadius(for: size), style: .continuous)
    return ZStack {
        previewPin(shot, size: size)
        PinArrivalGlow(shape: shape, strength: strength)
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
    }
}

#Preview("Arrival: the border from out to the top of a breath, on a desktop picture") {
    PinPreviewStage {
        HStack(spacing: 24) {
            ForEach([0.0, 0.25, 0.6, 1.0], id: \.self) { strength in
                previewArrival(
                    previewDisplay, size: CGSize(width: 302, height: 196), strength: strength)
            }
        }
    }
}

#Preview("Arrival: the border on a white, a black and a picture of the accent color") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewArrival(
                PreviewShots.plain(1), size: CGSize(width: 300, height: 200), strength: 1)
            previewArrival(
                PreviewShots.plain(0), size: CGSize(width: 300, height: 200), strength: 1)
            previewArrival(
                PreviewShots.solid(.controlAccentColor), size: CGSize(width: 300, height: 200),
                strength: 1)
        }
    }
}

#Preview("Arrival: it breathes once, slowly, and goes out; refresh the preview to see it again") {
    PinPreviewStage {
        previewPin(
            previewDisplay, size: previewSize,
            look: PinLook(arrival: PinArrival(startedAt: Date())))
    }
}

#Preview("Hovering a corner: it lights up, in a full pin, a compact one and a strip") {
    PinPreviewStage {
        VStack(spacing: 24) {
            HStack(spacing: 24) {
                ForEach(PinGeometry.Corner.allCases, id: \.self) { corner in
                    previewPin(
                        previewDisplay, size: CGSize(width: 200, height: 130),
                        look: PinLook(isHovering: true, zone: .corner(corner)))
                }
            }
            HStack(alignment: .top, spacing: 24) {
                previewPin(
                    previewDisplay, size: CGSize(width: 100, height: 60),
                    look: PinLook(isHovering: true, zone: .corner(.bottomRight)))
                previewPin(
                    previewDisplay, size: CGSize(width: 300, height: 28),
                    look: PinLook(isHovering: true, zone: .corner(.topLeft)))
                previewPin(
                    previewDisplay, size: CGSize(width: 200, height: 130),
                    look: PinLook(isHovering: true, zone: .corner(.topRight)))
            }
        }
    }
}

#Preview("Hovering an edge: it lights up, in a full pin, a compact one and a strip") {
    PinPreviewStage {
        VStack(spacing: 24) {
            HStack(spacing: 24) {
                ForEach(PinGeometry.Edge.allCases, id: \.self) { edge in
                    previewPin(
                        previewDisplay, size: CGSize(width: 200, height: 130),
                        look: PinLook(isHovering: true, zone: .edge(edge)))
                }
            }
            HStack(alignment: .top, spacing: 24) {
                previewPin(
                    previewDisplay, size: CGSize(width: 100, height: 60),
                    look: PinLook(isHovering: true, zone: .edge(.right)))
                previewPin(
                    previewDisplay, size: CGSize(width: 300, height: 28),
                    look: PinLook(isHovering: true, zone: .edge(.top)))
                previewPin(
                    previewDisplay, size: CGSize(width: 300, height: 28),
                    look: PinLook(isHovering: true, zone: .edge(.bottom)))
                previewPin(
                    previewDisplay, size: CGSize(width: 28, height: 200),
                    look: PinLook(isHovering: true, zone: .edge(.left)))
            }
        }
    }
}

#Preview("Hovering: a bright and a dark picture") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewPin(
                PreviewShots.plain(1), size: CGSize(width: 300, height: 200),
                look: PinLook(isHovering: true))
            previewPin(
                PreviewShots.plain(0), size: CGSize(width: 300, height: 200),
                look: PinLook(isHovering: true))
        }
    }
}

#Preview("Hovering an edge: the border lights up on a bright and on a dark picture") {
    HStack(spacing: 0) {
        PinPreviewStage(background: .white) {
            previewPin(
                PreviewShots.plain(1), size: CGSize(width: 300, height: 200),
                look: PinLook(isHovering: true, zone: .edge(.right)))
        }
        PinPreviewStage(background: .black) {
            previewPin(
                PreviewShots.plain(0), size: CGSize(width: 300, height: 200),
                look: PinLook(isHovering: true, zone: .edge(.bottom)))
        }
    }
}

#Preview("Hovering: from the smallest full pin to a strip too thin for buttons") {
    PinPreviewStage {
        HStack(alignment: .top, spacing: 24) {
            previewPin(
                previewDisplay, size: CGSize(width: 120, height: 80),
                look: PinLook(isHovering: true))
            previewPin(
                previewDisplay, size: CGSize(width: 119, height: 80),
                look: PinLook(isHovering: true))
            previewPin(
                previewDisplay, size: CGSize(width: 100, height: 60),
                look: PinLook(isHovering: true))
            previewPin(
                previewDisplay, size: CGSize(width: 64, height: 64), look: PinLook(isHovering: true)
            )
            previewPin(
                previewDisplay, size: CGSize(width: 240, height: 28),
                look: PinLook(isHovering: true))
            previewPin(
                previewDisplay, size: CGSize(width: 240, height: 27),
                look: PinLook(isHovering: true))
        }
    }
}

#Preview("Resizing: the percentage, and a pin too narrow for it") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewPin(
                previewDisplay, size: CGSize(width: 300, height: 195),
                look: PinLook(isHovering: true, percent: 75))
            previewPin(
                previewDisplay, size: CGSize(width: 80, height: 52), look: PinLook(percent: 5))
            previewPin(
                previewDisplay, size: CGSize(width: 79, height: 51), look: PinLook(percent: 5))
        }
    }
}

#Preview("Stretched: two percentages, and a pin too narrow for them") {
    PinPreviewStage {
        HStack(alignment: .top, spacing: 24) {
            previewPin(
                previewDisplay, size: CGSize(width: 400, height: 150),
                look: PinLook(
                    isHovering: true, percent: 66, heightPercent: 25, zone: .edge(.right)))
            previewPin(
                previewDisplay, size: CGSize(width: 200, height: 300),
                look: PinLook(
                    isHovering: true, percent: 33, heightPercent: 50, zone: .edge(.top)))
            previewPin(
                previewDisplay, size: CGSize(width: 120, height: 200),
                look: PinLook(isHovering: true, percent: 20, heightPercent: 33))
            previewPin(
                previewDisplay, size: CGSize(width: 119, height: 200),
                look: PinLook(isHovering: true, percent: 20, heightPercent: 33))
        }
    }
}

#Preview("The badge of a drop that was taken: with words, a check only, in a compact pin") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewPin(
                previewDisplay, size: CGSize(width: 300, height: 195),
                look: PinLook(isHovering: true, showsDropBadge: true))
            previewPin(
                previewDisplay, size: CGSize(width: 159, height: 104),
                look: PinLook(isHovering: true, showsDropBadge: true))
            previewPin(
                previewDisplay, size: CGSize(width: 100, height: 60),
                look: PinLook(isHovering: true, showsDropBadge: true))
        }
    }
}

#Preview("Dragged out: the picture is faded, and there are no controls") {
    PinPreviewStage {
        previewPin(
            previewDisplay, size: CGSize(width: 400, height: 260),
            look: PinLook(isHovering: true, isDragSource: true))
    }
}

#Preview("A window: its transparent corners stay") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewPin(PinPreviews.window(), size: CGSize(width: 360, height: 270))
            previewPin(
                PinPreviews.window(), size: CGSize(width: 360, height: 270),
                look: PinLook(isHovering: true))
        }
    }
}

#Preview("Dark appearance") {
    PinPreviewStage {
        HStack(spacing: 24) {
            previewPin(previewDisplay, size: CGSize(width: 300, height: 195))
            previewPin(
                previewDisplay, size: CGSize(width: 300, height: 195),
                look: PinLook(
                    isHovering: true, percent: 75, showsDropBadge: true,
                    zone: .corner(.bottomRight)))
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Simplified Chinese") {
    PinPreviewStage {
        previewPin(
            previewDisplay, size: previewSize,
            look: PinLook(isHovering: true, showsDropBadge: true))
    }
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
