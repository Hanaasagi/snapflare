import CoreGraphics
import SwiftUI

/// The screenshot alone, filled into the box of the thumbnail from the center and cut off at the
/// rounded corners. It is what the thumbnail shows under its badge, and the image that follows the
/// cursor when the thumbnail is dragged.
struct ThumbnailPicture: View {
    static let cornerRadius: CGFloat = 10
    static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    let shot: Shot

    var body: some View {
        let box = ThumbnailGeometry.boxSize(for: shot.pointSize)
        // Fill the box from the center and cut off what sticks out, never stretch.
        Image(decorative: shot.image, scale: shot.scale)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: box.width, height: box.height)
            .clipped()
            .clipShape(Self.shape)
    }
}

/// What the thumbnail looks like: the screenshot, the "Copied" badge, and on hover a dimmed image
/// with a pin button, a close button and the hint to click to edit.
///
/// It only draws. Hover, press, drag and the clicks on the close button belong to AppKit
/// (`ThumbnailContentView`), because the thumbnail lives in a panel that never becomes key, where
/// SwiftUI's own hover and buttons are not dependable. The buttons are drawn where
/// `ThumbnailGeometry` says they are, so the hit areas of the clicks and the picture agree.
struct ThumbnailView: View {
    /// The gap between the badge and the top and left edges.
    private static let badgeInset: CGFloat = 6
    /// How dark the badge and the close button are. They have a fixed dark background with white
    /// content, so they read on a white screenshot and on a black one.
    static let chromeOpacity = 0.6
    /// How large the pictures on the pin and close buttons are, in points: the pin and the cross
    /// of the bars (`EditorIcon`), 1.2 points thick, in the 20 point discs.
    static let glyphSize: CGFloat = 14

    let shot: Shot
    /// The cursor is over the thumbnail: the image dims and the buttons show.
    var isHovering = false

    var body: some View {
        let box = ThumbnailGeometry.boxSize(for: shot.pointSize)
        ZStack(alignment: .topLeading) {
            ThumbnailPicture(shot: shot)
            Color.black.opacity(isHovering ? 0.3 : 0)
            badge(boxWidth: box.width)
            pinButton
            closeButton
            editHint(in: box)
        }
        .frame(width: box.width, height: box.height)
        .clipShape(ThumbnailPicture.shape)
        .overlay(
            ThumbnailPicture.shape.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    @ViewBuilder
    private func badge(boxWidth: CGFloat) -> some View {
        switch ThumbnailGeometry.badgeStyle(width: boxWidth, isHovering: isHovering) {
        case .text:
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle.fill")
                Text("thumbnail.badge.copied", bundle: .snapflare)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.black.opacity(Self.chromeOpacity)))
            .padding(Self.badgeInset)
        case .checkOnly:
            // The same size as the buttons, so that it fits beside them: the pin and close
            // buttons take 6 + 20 + 4 + 20 + 6 = 56 points of a thumbnail.
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(
                    width: ThumbnailGeometry.closeButtonDiameter,
                    height: ThumbnailGeometry.closeButtonDiameter
                )
                .background(Circle().fill(Color.black.opacity(Self.chromeOpacity)))
                .padding(Self.badgeInset)
        case .hidden:
            // On the smallest thumbnails the pin button takes the place of the badge while the
            // pointer is over them.
            EmptyView()
        }
    }

    /// "Click to Edit" in the middle, while the cursor is on the thumbnail: it is what a click
    /// does. A thumbnail without room for it does not have it.
    @ViewBuilder
    private func editHint(in box: CGSize) -> some View {
        if isHovering && ThumbnailGeometry.showsEditHint(in: box) {
            Text("thumbnail.edit", bundle: .snapflare)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(Self.chromeOpacity)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    /// Left of the close button, with the gap `ThumbnailGeometry` has between them.
    private var pinButton: some View {
        EditorIconView(icon: .pin, size: Self.glyphSize)
            .foregroundStyle(.white)
            .frame(
                width: ThumbnailGeometry.closeButtonDiameter,
                height: ThumbnailGeometry.closeButtonDiameter
            )
            .background(Circle().fill(Color.black.opacity(Self.chromeOpacity)))
            .padding(.top, ThumbnailGeometry.closeButtonInset)
            .padding(
                .trailing,
                ThumbnailGeometry.closeButtonInset + ThumbnailGeometry.closeButtonDiameter
                    + ThumbnailGeometry.pinButtonGap
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .opacity(isHovering ? 1 : 0)
    }

    private var closeButton: some View {
        EditorIconView(icon: .cancel, size: Self.glyphSize)
            .foregroundStyle(.white)
            .frame(
                width: ThumbnailGeometry.closeButtonDiameter,
                height: ThumbnailGeometry.closeButtonDiameter
            )
            .background(Circle().fill(Color.black.opacity(Self.chromeOpacity)))
            .padding(ThumbnailGeometry.closeButtonInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .opacity(isHovering ? 1 : 0)
    }
}

// MARK: - Previews

/// Synthetic screenshots for the previews. Nothing here comes from the screen.
enum PreviewShots {
    /// A made-up desktop: a gradient with a window, a red circle in the top left corner and a
    /// green square in the bottom right one, so it is easy to see what a crop cuts off.
    static func desktop(width: Int, height: Int) -> Shot {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [
                CGColor(red: 0.25, green: 0.45, blue: 0.85, alpha: 1),
                CGColor(red: 0.55, green: 0.3, blue: 0.75, alpha: 1),
            ] as CFArray,
            locations: [0, 1])!
        context.drawLinearGradient(
            gradient, start: .zero, end: CGPoint(x: width, y: height), options: [])
        let w = CGFloat(width)
        let h = CGFloat(height)
        let side = min(w, h)
        context.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1))
        context.fill(CGRect(x: w * 0.2, y: h * 0.2, width: w * 0.6, height: h * 0.6))
        context.setFillColor(CGColor(red: 0.8, green: 0.8, blue: 0.84, alpha: 1))
        context.fill(
            CGRect(x: w * 0.2, y: h * 0.8 - side * 0.08, width: w * 0.6, height: side * 0.08))
        context.setFillColor(CGColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1))
        context.fillEllipse(
            in: CGRect(x: 0, y: h - side * 0.18, width: side * 0.18, height: side * 0.18))
        context.setFillColor(CGColor(red: 0.2, green: 0.7, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: w - side * 0.18, y: 0, width: side * 0.18, height: side * 0.18))
        return Shot(image: context.makeImage()!, scale: 1)
    }

    /// A screenshot of one gray: white or black, to try the badge on both.
    static func plain(_ gray: CGFloat) -> Shot {
        solid(NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
    }

    /// A screenshot of one color, to try what is drawn over it on a picture of the same color.
    static func solid(_ color: NSColor) -> Shot {
        let context = CGContext(
            data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor((color.usingColorSpace(.sRGB) ?? color).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        return Shot(image: context.makeImage()!, scale: 2)
    }
}

/// The desktop the thumbnail floats over, so the previews show it against something.
private struct PreviewStage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(24)
            .background(Color.gray.opacity(0.35))
    }
}

#Preview("Full display, 16:10") {
    PreviewStage { ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982)) }
}

#Preview("Hovering: dimmed, with the pin and close buttons") {
    PreviewStage {
        ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982), isHovering: true)
    }
}

#Preview("Hovering: the hint, on a thumbnail with just enough room and on one without") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.desktop(width: 120, height: 80), isHovering: true)
            ThumbnailView(shot: PreviewShots.desktop(width: 119, height: 80), isHovering: true)
            ThumbnailView(shot: PreviewShots.desktop(width: 5120, height: 1440), isHovering: true)
        }
    }
}

#Preview("Hovering: the badge in its three modes, text, check mark and none") {
    PreviewStage {
        HStack(alignment: .top, spacing: 16) {
            // 200 points wide: the words, with room beside the two buttons.
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982), isHovering: true)
            // From 80 to 135 points: the check mark only.
            ThumbnailView(shot: PreviewShots.desktop(width: 110, height: 72), isHovering: true)
            ThumbnailView(shot: PreviewShots.desktop(width: 80, height: 60), isHovering: true)
            // Below 80 points: the pin button takes the place of the badge.
            ThumbnailView(shot: PreviewShots.desktop(width: 56, height: 56), isHovering: true)
        }
    }
}

#Preview("The same four at rest: the badge is always there") {
    PreviewStage {
        HStack(alignment: .top, spacing: 16) {
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982))
            ThumbnailView(shot: PreviewShots.desktop(width: 110, height: 72))
            ThumbnailView(shot: PreviewShots.desktop(width: 80, height: 60))
            ThumbnailView(shot: PreviewShots.desktop(width: 56, height: 56))
        }
    }
}

#Preview("Pin and close buttons on a white and on a black screenshot") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.plain(1), isHovering: true)
            ThumbnailView(shot: PreviewShots.plain(0), isHovering: true)
        }
    }
}

#Preview("Wide, 3.6:1, just above the floor") {
    PreviewStage { ThumbnailView(shot: PreviewShots.desktop(width: 5120, height: 1440)) }
}

#Preview("Thin strip: the floor, cropped around the center") {
    PreviewStage { ThumbnailView(shot: PreviewShots.desktop(width: 3000, height: 50)) }
}

#Preview("Portrait") {
    PreviewStage { ThumbnailView(shot: PreviewShots.desktop(width: 956, height: 1470)) }
}

#Preview("Tiny: the floor on both sides") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.desktop(width: 20, height: 20))
            ThumbnailView(shot: PreviewShots.desktop(width: 20, height: 20), isHovering: true)
        }
    }
}

#Preview("Badge on a white and on a black screenshot") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.plain(1))
            ThumbnailView(shot: PreviewShots.plain(0))
        }
    }
}

#Preview("Dark appearance") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982))
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982), isHovering: true)
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Simplified Chinese") {
    PreviewStage {
        HStack(spacing: 16) {
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982))
            ThumbnailView(shot: PreviewShots.desktop(width: 1512, height: 982), isHovering: true)
        }
    }
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}
