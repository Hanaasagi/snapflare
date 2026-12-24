import AppKit
import CoreGraphics
import SwiftUI

/// Previews of the magnifier card over made-up desktops. The card is a real
/// `SelectionMagnifierView`; the patch and the state are synthetic, so the edge, the shadow and the
/// info area can be reviewed in light and dark appearances and over any pixel content.
private enum MagnifierPreviewPatch {
    enum Kind {
        case dark
        case light
        case colorful
        case gradient
    }

    static func image(_ kind: Kind) -> CGImage {
        let n = PixelSampler.cellCount
        let side = CGFloat(n)
        let ctx = CGContext(
            data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        switch kind {
        case .dark:
            ctx.setFillColor(CGColor(red: 0.157, green: 0.173, blue: 0.204, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
        case .light:
            ctx.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
        case .colorful:
            let half = CGFloat(n) / 2
            let quadrants: [(CGRect, CGColor)] = [
                (
                    CGRect(x: 0, y: 0, width: half, height: half),
                    CGColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1)
                ),
                (
                    CGRect(x: half, y: 0, width: half, height: half),
                    CGColor(red: 0.2, green: 0.7, blue: 0.3, alpha: 1)
                ),
                (
                    CGRect(x: 0, y: half, width: half, height: half),
                    CGColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)
                ),
                (
                    CGRect(x: half, y: half, width: half, height: half),
                    CGColor(red: 0.95, green: 0.8, blue: 0.2, alpha: 1)
                ),
            ]
            for (rect, color) in quadrants {
                ctx.setFillColor(color)
                ctx.fill(rect)
            }
        case .gradient:
            ctx.drawLinearGradient(
                CGGradient(
                    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                    colors: [
                        CGColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1),
                        CGColor(red: 0.9, green: 0.9, blue: 0.92, alpha: 1),
                    ] as CFArray, locations: [0, 1])!,
                start: .zero, end: CGPoint(x: side, y: side), options: [])
        }
        return ctx.makeImage()!
    }

    static func centerColor(_ kind: Kind) -> MagnifierColor? {
        let color: CGColor
        switch kind {
        case .dark: color = CGColor(red: 0.157, green: 0.173, blue: 0.204, alpha: 1)
        case .light: color = CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1)
        case .colorful: color = CGColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1)
        case .gradient: color = CGColor(gray: 0.5, alpha: 1)
        }
        return MagnifierColor(color)
    }
}

private struct MagnifierPreview: NSViewRepresentable {
    let dark: Bool
    let kind: MagnifierPreviewPatch.Kind
    var format: MagnifierColorFormat = .hex
    var ratio: SelectionRatio = .free
    var isDragging = false
    var purpose: SelectionPurpose = .screenshot
    var locale = Locale(identifier: "en_US")

    func makeNSView(context: Context) -> SelectionMagnifierView {
        let view = SelectionMagnifierView(locale: locale)
        view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: SelectionMagnifierView, context: Context) {
        let size = MagnifierPlacement.cardSize
        view.state = MagnifierCardState(
            display: 1,
            cardFrame: CGRect(origin: .zero, size: size),
            patch: MagnifierPreviewPatch.image(kind),
            color: MagnifierPreviewPatch.centerColor(kind),
            deviceX: 2297,
            deviceY: 1101,
            colorFormat: format,
            isCopied: false,
            ratio: ratio,
            isDragging: isDragging,
            purpose: purpose,
            scale: 2)
    }
}

private struct MagnifierStage: View {
    let dark: Bool
    let kind: MagnifierPreviewPatch.Kind
    var format: MagnifierColorFormat = .hex
    var ratio: SelectionRatio = .free
    var isDragging = false
    var purpose: SelectionPurpose = .screenshot
    var locale = Locale(identifier: "en_US")

    var body: some View {
        ZStack {
            LinearGradient(
                colors: dark
                    ? [
                        Color(red: 0.08, green: 0.09, blue: 0.12),
                        Color(red: 0.16, green: 0.18, blue: 0.22),
                    ]
                    : [
                        Color(red: 0.82, green: 0.86, blue: 0.92),
                        Color(red: 0.95, green: 0.93, blue: 0.9),
                    ],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            MagnifierPreview(
                dark: dark, kind: kind, format: format, ratio: ratio, isDragging: isDragging,
                purpose: purpose, locale: locale)
        }
        .frame(width: 220, height: 360)
    }
}

private struct MagnifierPair: View {
    let kind: MagnifierPreviewPatch.Kind
    var format: MagnifierColorFormat = .hex
    var ratio: SelectionRatio = .free
    var isDragging = false
    var purpose: SelectionPurpose = .screenshot

    var body: some View {
        HStack(spacing: 12) {
            MagnifierStage(
                dark: false, kind: kind, format: format, ratio: ratio, isDragging: isDragging,
                purpose: purpose)
            MagnifierStage(
                dark: true, kind: kind, format: format, ratio: ratio, isDragging: isDragging,
                purpose: purpose)
        }
        .padding(12)
    }
}

#Preview("Dark pixel well, the reported edge case") {
    MagnifierPair(kind: .dark)
}

#Preview("Light pixel well") {
    MagnifierPair(kind: .light)
}

#Preview("Colorful pixel well") {
    MagnifierPair(kind: .colorful)
}

#Preview("Gradient pixel well") {
    MagnifierPair(kind: .gradient)
}

#Preview("RGB format") {
    MagnifierPair(kind: .dark, format: .rgb)
}

#Preview("Locked ratio") {
    MagnifierPair(kind: .dark, ratio: .r16x9)
}

#Preview("Dragging: R, C and Space dim") {
    MagnifierPair(kind: .dark, isDragging: true)
}

#Preview("Scrolling purpose: Space says region capture") {
    MagnifierPair(kind: .dark, purpose: .scrollingCapture)
}

#Preview("Simplified Chinese") {
    MagnifierStage(dark: false, kind: .dark, locale: Locale(identifier: "zh-Hans"))
}
