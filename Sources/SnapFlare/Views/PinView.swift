import AppKit
import SwiftUI

/// What a pin looks like: the screenshot, and over it, as a pin is used, the button that unpins
/// it, the handle that drags the picture out, marks in the corners that resize it, the share of
/// the actual size while it is resized, and the badge of a drop that was taken (F-105).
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
                PinControlsLayer(size: size, showsControls: look.showsControls)
                PinPercentLayer(size: size, percent: look.percent)
                PinDropBadgeLayer(size: size, isShown: look.showsDropBadge)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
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

/// The unpin button, the drag-out handle and the corner marks, which show while the pointer is on
/// the pin.
private struct PinControlsLayer: View {
    let size: CGSize
    let showsControls: Bool

    var body: some View {
        let bounds = CGRect(origin: .zero, size: size)
        ZStack {
            ForEach(PinGeometry.Corner.allCases, id: \.self) { corner in
                if let frame = PinAppearance.cornerMarkFrame(corner, in: size) {
                    PinCornerMarkView(corner: corner).placed(at: frame)
                }
            }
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
        Image(systemName: PinAppearance.unpinSymbol)
            .font(.system(size: diameter > 20 ? 11 : 9, weight: .bold))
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

/// The L in a corner of a pin: white, with a dark edge so that it shows on a light picture and on
/// a dark one.
private struct PinCornerMarkView: View {
    let corner: PinGeometry.Corner

    var body: some View {
        ZStack {
            PinCornerMark(corner: corner)
                .stroke(
                    Color.black.opacity(0.5),
                    style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            PinCornerMark(corner: corner)
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct PinCornerMark: Shape {
    let corner: PinGeometry.Corner

    func path(in rect: CGRect) -> Path {
        // SwiftUI's origin is the top-left corner. The elbow is the corner of the square that is
        // nearest to the corner of the pin.
        let elbow = CGPoint(
            x: corner.isRight ? rect.maxX : rect.minX, y: corner.isTop ? rect.minY : rect.maxY)
        var path = Path()
        path.move(to: CGPoint(x: elbow.x, y: corner.isTop ? rect.maxY : rect.minY))
        path.addLine(to: elbow)
        path.addLine(to: CGPoint(x: corner.isRight ? rect.minX : rect.maxX, y: elbow.y))
        return path
    }
}

// MARK: - Percentage and badge

/// "75%" in the middle of the pin, while it is resized.
private struct PinPercentLayer: View {
    let size: CGSize
    let percent: Int?

    var body: some View {
        ZStack {
            if let percent, PinControls.showsPercent(inWidth: size.width) {
                Text(verbatim: "\(percent)%")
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
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(28)
            .background(Color.gray.opacity(0.35))
    }
}

@MainActor private let previewDisplay = PreviewShots.desktop(width: 1470, height: 956)
private let previewSize = CGSize(width: 605, height: 393)

#Preview("At rest: only the picture") {
    PinPreviewStage { previewPin(previewDisplay, size: previewSize) }
}

#Preview("Hovering: every control") {
    PinPreviewStage {
        previewPin(previewDisplay, size: previewSize, look: PinLook(isHovering: true))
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
                look: PinLook(isHovering: true, percent: 75, showsDropBadge: true))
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
