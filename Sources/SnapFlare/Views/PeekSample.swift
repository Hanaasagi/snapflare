import SwiftUI

/// Pictures made in code for the previews of the preview window (F-013 "空格预览"), and the
/// views that show them: no real screenshot is read.
enum PeekSample {
    /// A picture of a window on a desktop, `width` by `height` pixels: a title bar, a sidebar, a
    /// picture and lines of text.
    static func screen(width: Int, height: Int) -> CGImage {
        draw(width: width, height: height) { context in
            let size = CGSize(width: width, height: height)
            let unit = CGFloat(min(width, height)) / 100
            context.setFillColor(red: 0.93, green: 0.94, blue: 0.96, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
            // The title bar, at the top: the context counts from the bottom.
            context.setFillColor(red: 0.82, green: 0.84, blue: 0.88, alpha: 1)
            context.fill(
                CGRect(x: 0, y: size.height - 6 * unit, width: size.width, height: 6 * unit))
            let lights = [(1.0, 0.38, 0.35), (1.0, 0.75, 0.25), (0.35, 0.8, 0.4)]
            for (index, color) in lights.enumerated() {
                context.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
                context.fillEllipse(
                    in: CGRect(
                        x: (2 + CGFloat(index) * 3) * unit, y: size.height - 4.2 * unit,
                        width: 2 * unit, height: 2 * unit))
            }
            // The sidebar and its rows.
            context.setFillColor(red: 0.86, green: 0.88, blue: 0.92, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 24 * unit, height: size.height - 6 * unit))
            context.setFillColor(red: 0.7, green: 0.74, blue: 0.82, alpha: 1)
            for row in 0..<8 {
                context.fill(
                    CGRect(
                        x: 3 * unit, y: size.height - (11 + CGFloat(row) * 5) * unit,
                        width: (row.isMultiple(of: 3) ? 12 : 16) * unit, height: 2 * unit))
            }
            // A picture, and lines of text under it.
            context.setFillColor(red: 0.35, green: 0.6, blue: 0.9, alpha: 1)
            context.fill(
                CGRect(
                    x: 28 * unit, y: size.height - 46 * unit, width: size.width - 32 * unit,
                    height: 36 * unit))
            context.setFillColor(red: 0.6, green: 0.64, blue: 0.7, alpha: 1)
            for line in 0..<6 {
                context.fill(
                    CGRect(
                        x: 28 * unit, y: size.height - (52 + CGFloat(line) * 5) * unit,
                        width: size.width - (line == 5 ? 80 : 40) * unit, height: 2 * unit))
            }
        }
    }

    /// A long page, `width` by `height` pixels, as a scrolling capture gives: sections of
    /// colors that change from the top down, each with a bar for a heading and lines of text.
    static func page(width: Int, height: Int) -> CGImage {
        draw(width: width, height: height) { context in
            let section = max(CGFloat(width) * 0.8, 200)
            let count = Int((CGFloat(height) / section).rounded(.up))
            for index in 0..<count {
                let top = CGFloat(height) - CGFloat(index) * section
                let hue = CGFloat(index) / CGFloat(max(count, 1))
                context.setFillColor(
                    NSColor(hue: hue, saturation: 0.18, brightness: 0.97, alpha: 1).cgColor)
                context.fill(CGRect(x: 0, y: top - section, width: CGFloat(width), height: section))
                context.setFillColor(
                    NSColor(hue: hue, saturation: 0.7, brightness: 0.7, alpha: 1).cgColor)
                context.fill(
                    CGRect(
                        x: section * 0.08, y: top - section * 0.2, width: section * 0.5,
                        height: section * 0.07))
                context.setFillColor(
                    NSColor(hue: hue, saturation: 0.25, brightness: 0.65, alpha: 1).cgColor)
                for line in 0..<5 {
                    context.fill(
                        CGRect(
                            x: section * 0.08, y: top - section * (0.34 + CGFloat(line) * 0.11),
                            width: CGFloat(width) - section * (line == 4 ? 0.7 : 0.16),
                            height: section * 0.04))
                }
            }
        }
    }

    private static func draw(
        width: Int, height: Int, _ body: (CGContext) -> Void
    ) -> CGImage {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        body(context)
        return context.makeImage()!
    }
}

/// A `PeekPictureView` in a preview: the real view, at the size of its window.
struct PeekSampleView: NSViewRepresentable {
    let picture: CGImage
    let layout: PeekGeometry.Layout

    func makeNSView(context: Context) -> PeekPictureView {
        let view = PeekPictureView(frame: CGRect(origin: .zero, size: layout.frame.size))
        view.show(picture, layout: layout)
        return view
    }

    func updateNSView(_ view: PeekPictureView, context: Context) {}
}

/// The screen in miniature: the drawer at the bottom and the preview where `PeekGeometry` puts
/// it, for screens of different sizes and pictures of different shapes. A picture that scrolls
/// shows its start.
struct PeekScreenSample: View {
    /// The screen, in points. The menu bar takes the top 38 of them.
    let screen: CGSize
    /// The size of the picture, in points.
    let picture: CGSize
    let image: CGImage
    /// How many points of the miniature are a point of the screen.
    var miniature: CGFloat = 0.35

    private var visible: CGRect {
        CGRect(x: 0, y: 0, width: screen.width, height: screen.height - 38)
    }

    private var drawer: CGRect {
        DrawerGeometry.frame(
            count: 12, screen: CGRect(origin: .zero, size: screen), visible: visible)
    }

    private var layout: PeekGeometry.Layout {
        PeekGeometry.layout(picture: picture, visible: visible, drawer: drawer)
    }

    var body: some View {
        let layout = layout
        let drawer = drawer
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.quaternary)
            Rectangle().fill(.tertiary)
                .frame(width: screen.width * miniature, height: 38 * miniature)
            RoundedRectangle(cornerRadius: 16 * miniature)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 16 * miniature).stroke(.separator))
                .frame(width: drawer.width * miniature, height: drawer.height * miniature)
                .offset(x: drawer.minX * miniature, y: (screen.height - drawer.maxY) * miniature)
            Image(decorative: image, scale: 1)
                .resizable()
                .frame(
                    width: layout.content.width * miniature,
                    height: layout.content.height * miniature
                )
                .frame(
                    width: layout.frame.width * miniature, height: layout.frame.height * miniature,
                    alignment: .top
                )
                .clipShape(RoundedRectangle(cornerRadius: 12 * miniature))
                .shadow(radius: 6)
                .offset(
                    x: layout.frame.minX * miniature,
                    y: (screen.height - layout.frame.maxY) * miniature)
        }
        .frame(width: screen.width * miniature, height: screen.height * miniature)
        .clipped()
    }
}

// MARK: - The picture in its window, at the real size

/// A window as `PeekGeometry` makes it for `picture` on a screen with the drawer at the bottom.
private func sampleLayout(picture: CGSize, screen: CGSize) -> PeekGeometry.Layout {
    let visible = CGRect(x: 0, y: 0, width: screen.width, height: screen.height - 38)
    let drawer = DrawerGeometry.frame(
        count: 12, screen: CGRect(origin: .zero, size: screen), visible: visible)
    return PeekGeometry.layout(picture: picture, visible: visible, drawer: drawer)
}

#Preview("Peek: a screenshot of the whole screen") {
    let layout = sampleLayout(
        picture: CGSize(width: 1512, height: 982), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.screen(width: 3024, height: 1964), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
}

#Preview("Peek: a window, shown at its real size") {
    let layout = sampleLayout(
        picture: CGSize(width: 640, height: 420), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.screen(width: 1280, height: 840), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
}

#Preview("Peek: a small picture, in the smallest window") {
    let layout = sampleLayout(
        picture: CGSize(width: 90, height: 40), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.screen(width: 180, height: 80), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
}

#Preview("Peek: a scrolling capture, 600 × 5000, scrolls") {
    let layout = sampleLayout(
        picture: CGSize(width: 600, height: 5000), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.page(width: 1200, height: 10000), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
}

#Preview("Peek: a wide capture scrolls sideways") {
    let layout = sampleLayout(
        picture: CGSize(width: 6000, height: 300), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.page(width: 12000, height: 600), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
}

#Preview("Peek: a scrolling capture, dark") {
    let layout = sampleLayout(
        picture: CGSize(width: 600, height: 5000), screen: CGSize(width: 1512, height: 982))
    PeekSampleView(picture: PeekSample.page(width: 1200, height: 10000), layout: layout)
        .frame(width: layout.frame.width, height: layout.frame.height)
        .padding(24)
        .preferredColorScheme(.dark)
}

// MARK: - On the screen

#Preview("Peek on a 14-inch screen: a whole screen, a window, a long capture") {
    let screen = CGSize(width: 1512, height: 982)
    HStack(spacing: 16) {
        PeekScreenSample(
            screen: screen, picture: CGSize(width: 1512, height: 982),
            image: PeekSample.screen(width: 3024, height: 1964))
        PeekScreenSample(
            screen: screen, picture: CGSize(width: 640, height: 420),
            image: PeekSample.screen(width: 1280, height: 840))
        PeekScreenSample(
            screen: screen, picture: CGSize(width: 600, height: 5000),
            image: PeekSample.page(width: 1200, height: 10000))
    }
    .padding(16)
}

#Preview("Peek on a 13-inch screen and on a 27-inch one") {
    HStack(spacing: 16) {
        PeekScreenSample(
            screen: CGSize(width: 1280, height: 800), picture: CGSize(width: 2560, height: 1440),
            image: PeekSample.screen(width: 2560, height: 1440))
        PeekScreenSample(
            screen: CGSize(width: 2560, height: 1440), picture: CGSize(width: 1512, height: 982),
            image: PeekSample.screen(width: 3024, height: 1964), miniature: 0.2)
        PeekScreenSample(
            screen: CGSize(width: 2560, height: 1440), picture: CGSize(width: 1200, height: 15000),
            image: PeekSample.page(width: 1200, height: 15000), miniature: 0.2)
    }
    .padding(16)
}
