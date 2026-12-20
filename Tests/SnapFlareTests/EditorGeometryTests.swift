import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("EditorGeometry")
struct EditorGeometryTests {
    /// The display of the probe in F-005: 1470 × 956 with a menu bar, so 1470 × 923 is visible.
    private let visible = CGRect(x: 0, y: 0, width: 1470, height: 923)
    /// What the system gave the window on the machine of the probe in F-005 (M10.4).
    private let chrome = EditorChrome.standard

    private struct Row: Sendable, CustomTestStringConvertible {
        let image: CGSize
        let content: CGSize
        let scale: CGFloat

        var testDescription: String { "\(Int(image.width)) × \(Int(image.height))" }
    }

    /// The table "尺寸（开窗规则的数据）" of F-005, row by row.
    private static let table: [Row] = [
        Row(
            image: CGSize(width: 160, height: 100), content: CGSize(width: 846, height: 360),
            scale: 1),
        Row(
            image: CGSize(width: 480, height: 300), content: CGSize(width: 846, height: 400),
            scale: 1),
        Row(
            image: CGSize(width: 800, height: 500), content: CGSize(width: 848, height: 600),
            scale: 1),
        Row(
            image: CGSize(width: 1200, height: 750), content: CGSize(width: 1248, height: 830),
            scale: 0.9749),
        Row(
            image: CGSize(width: 1512, height: 982), content: CGSize(width: 1323, height: 830),
            scale: 0.7553),
        Row(
            image: CGSize(width: 2560, height: 1440), content: CGSize(width: 1323, height: 830),
            scale: 0.5072),
        Row(
            image: CGSize(width: 3008, height: 1692), content: CGSize(width: 1323, height: 830),
            scale: 0.4329),
        Row(
            image: CGSize(width: 600, height: 6000), content: CGSize(width: 846, height: 830),
            scale: 0.1286),
        Row(
            image: CGSize(width: 6000, height: 400), content: CGSize(width: 1323, height: 500),
            scale: 0.2187),
        Row(
            image: CGSize(width: 1920, height: 1080), content: CGSize(width: 1323, height: 830),
            scale: 0.6722),
    ]

    @Test("the window opens as large as the table in the specification says", arguments: table)
    private func openingSize(row: Row) {
        let content = EditorGeometry.contentSize(forImage: row.image, in: visible, chrome: chrome)
        #expect(content == row.content)

        // The canvas is what is left of the content under the bar.
        let viewport = CGSize(width: content.width, height: content.height - chrome.barHeight)
        let scale = EditorGeometry.fitScale(imageSize: row.image, viewport: viewport)
        #expect(scale == row.scale)

        // Rounded down, so the image with its border is never a hair larger than the viewport
        // (which is what makes a scroller appear).
        #expect(scale * (row.image.width + 48) <= viewport.width)
        #expect(scale * (row.image.height + 48) <= viewport.height)
    }

    @Test("the narrowest window is 846 points wide: the bar, and the room for the lights")
    func narrowestWindow() {
        #expect(EditorGeometry.minimumContentSize == CGSize(width: 846, height: 360))
    }

    @Test("the narrowest window is wider by what the lights take, whatever the system gives")
    func narrowestWindowFollowsTheChrome() {
        let wide = EditorChrome(barHeight: 60, leadingInset: 100)
        #expect(
            EditorGeometry.minimumContent(for: wide)
                == CGSize(width: EditorGeometry.barContentWidth + 100, height: 360))
        #expect(
            EditorGeometry.minimumContent(for: .standard)
                == CGSize(width: EditorGeometry.barContentWidth + 85, height: 360))
    }

    @Test("the panel of the decoration is 264 points wide")
    func panelWidth() {
        #expect(EditorGeometry.decorationPanelWidth == 264)
    }

    @Test("a higher bar takes the room from the canvas: the window is as high as the picture needs")
    func higherBar() {
        let high = EditorChrome(barHeight: 60, leadingInset: 85)
        let content = EditorGeometry.contentSize(
            forImage: CGSize(width: 800, height: 500), in: visible, chrome: high)
        #expect(content == CGSize(width: 848, height: 608))
    }

    @Test("a display too small for the least content gets the least content")
    func smallDisplay() {
        let tiny = CGRect(x: 0, y: 0, width: 400, height: 300)
        let content = EditorGeometry.contentSize(
            forImage: CGSize(width: 2000, height: 1000), in: tiny, chrome: chrome)
        #expect(content == EditorGeometry.minimumContentSize)
        #expect(content == CGSize(width: 846, height: 360))
    }

    @Test("90% of a visible area that is not whole points is rounded down")
    func fractionalVisibleArea() {
        // 1001 × 0.9 = 900.9, and a height of 801.5 gives 721.35 as 90% and 713.5 with the
        // clearance above and below left out: the smaller of the two, rounded down, is 713.
        let area = CGRect(x: 0, y: 0, width: 1001, height: 801.5)
        let content = EditorGeometry.contentSize(
            forImage: CGSize(width: 5000, height: 4000), in: area, chrome: chrome)
        #expect(content == CGSize(width: 900, height: 713))
    }

    @Test("on a display that is not high the window leaves 44 points above and below it")
    func clearanceOnALowDisplay() {
        // 90% of 600 is 540; 600 less 44 above and 44 below is 512, which is less.
        let low = CGRect(x: 0, y: 0, width: 1280, height: 600)
        let content = EditorGeometry.contentSize(
            forImage: CGSize(width: 3000, height: 3000), in: low, chrome: chrome)
        #expect(content.height == 512)
        let frame = EditorGeometry.windowFrame(contentSize: content, in: low)
        #expect(low.maxY - frame.maxY == 44)
        #expect(frame.minY - low.minY == 44)
    }

    @Test(
        "a window that opens has room above its bar for the layer of the attributes, whichever display",
        arguments: [600.0, 700, 800, 923, 1080, 1440])
    func layerFitsAboveAWindowThatOpens(height: CGFloat) {
        let area = CGRect(x: 0, y: 25, width: 1512, height: height)
        let content = EditorGeometry.contentSize(
            forImage: CGSize(width: 4000, height: 4000), in: area, chrome: chrome)
        let frame = EditorGeometry.windowFrame(contentSize: content, in: area)
        #expect(area.maxY - frame.maxY >= EditorGeometry.layerClearance)
        #expect(frame.minY - area.minY >= EditorGeometry.layerClearance)

        // A button in the bar, as the system's bar has them: 24 points high in the middle of it.
        let button = CGRect(
            x: frame.minX + 300, y: frame.maxY - chrome.barHeight / 2 - 12, width: 28, height: 24)
        let layer = AttributeLayerGeometry.place(
            anchor: button, window: frame, visible: area,
            size: CGSize(width: 512, height: AttributeLayerGeometry.layerHeight))
        #expect(layer.edge == .above)
    }

    @Test("the clearance a window opens with holds the layer above it, with room to spare")
    func clearanceHoldsTheLayer() {
        // The bar is 52 points high and the buttons 24, so a button is 14 from the top of the
        // window; the tip of the caret is 3 above it; the layer is 47 high.
        let reach =
            AttributeLayerGeometry.layerHeight + AttributeLayerGeometry.tipGap
            - (chrome.barHeight - 24) / 2
        #expect(reach == 36)
        #expect(reach + AttributeLayerGeometry.screenMargin <= EditorGeometry.layerClearance)
    }

    @Test("an image of a fraction of a point gets whole points around it, rounded up")
    func halfPointImage() {
        // A quarter would be rounded down to the nearest whole point; it is rounded up, so that
        // the image still fits when it is shown at 100%.
        let quarter = EditorGeometry.contentSize(
            forImage: CGSize(width: 800.25, height: 500.25), in: visible, chrome: chrome)
        #expect(quarter == CGSize(width: 849, height: 601))

        let half = EditorGeometry.contentSize(
            forImage: CGSize(width: 800.5, height: 500.5), in: visible, chrome: chrome)
        #expect(half == CGSize(width: 849, height: 601))
    }

    @Test("the window is in the middle of the visible area, on whole points")
    func windowFrame() {
        let area = CGRect(x: 100, y: 50, width: 1000, height: 800)
        let frame = EditorGeometry.windowFrame(
            contentSize: CGSize(width: 600, height: 360), in: area)
        #expect(frame == CGRect(x: 300, y: 270, width: 600, height: 360))

        // 73.5 and 46.5 would be between two pixels; the window goes to the next whole point.
        let odd = EditorGeometry.windowFrame(
            contentSize: CGSize(width: 1323, height: 830), in: visible)
        #expect(odd == CGRect(x: 74, y: 47, width: 1323, height: 830))
    }

    @Test("a viewport or an image without size fits at the least scale")
    func degenerateFit() {
        let viewport = CGSize(width: 800, height: 600)
        #expect(EditorGeometry.fitScale(imageSize: .zero, viewport: viewport) == 0.05)
        #expect(
            EditorGeometry.fitScale(imageSize: CGSize(width: 100, height: 100), viewport: .zero)
                == 0.05)
    }

    @Test("the fit of the width is the fit of the whole when the width holds it back")
    func fitWidth() {
        // 1512 × 982 in 1323 × 722: the height holds it back, and the width alone allows 0.848.
        let image = CGSize(width: 1512, height: 982)
        let viewport = CGSize(width: 1323, height: 722)
        #expect(EditorGeometry.fitScale(imageSize: image, viewport: viewport) == 0.7009)
        #expect(EditorGeometry.fitWidthScale(imageSize: image, viewport: viewport) == 0.848)

        // 6000 × 400: the width holds it back, and it is the same.
        let wide = CGSize(width: 6000, height: 400)
        #expect(
            EditorGeometry.fitWidthScale(imageSize: wide, viewport: viewport)
                == EditorGeometry.fitScale(imageSize: wide, viewport: viewport))
    }

    @Test("the fit of the width is never more than 100%, and is rounded down like the fit")
    func fitWidthLimits() {
        let viewport = CGSize(width: 1323, height: 722)
        #expect(
            EditorGeometry.fitWidthScale(
                imageSize: CGSize(width: 100, height: 9000), viewport: viewport)
                == 1)
        // 1323 ÷ 3048 = 0.43406…: the image with its border is not a hair wider than the viewport.
        let wide = CGSize(width: 3000, height: 9000)
        let scale = EditorGeometry.fitWidthScale(imageSize: wide, viewport: viewport)
        #expect(scale == 0.434)
        #expect(scale * (wide.width + 48) <= viewport.width)
        #expect(EditorGeometry.fitWidthScale(imageSize: .zero, viewport: viewport) == 0.05)
        #expect(
            EditorGeometry.fitWidthScale(
                imageSize: CGSize(width: 100, height: 100), viewport: .zero)
                == 0.05)
    }

    @Test("a picture is legible whole from half of its size on")
    func legibleScale() {
        #expect(EditorGeometry.legibleScale == 0.5)
    }

    @Test("a very long image fits no smaller than 5%")
    func fitIsAtLeastFivePercent() {
        let scale = EditorGeometry.fitScale(
            imageSize: CGSize(width: 100_000, height: 100),
            viewport: CGSize(width: 600, height: 280))
        #expect(scale == 0.05)
    }

    @Test("zooming steps by 1.25 and stays between 5% and 1600%")
    func zoomSteps() {
        var scale: CGFloat = 0.7009
        var seen: [CGFloat] = []
        for _ in 0..<3 {
            scale = EditorGeometry.zoomedIn(from: scale)
            seen.append(scale)
        }
        // The probe in F-005: 0.7009 → 0.8761 → 1.0952 → 1.3689.
        for (value, expected) in zip(seen, [0.8761, 1.0952, 1.3689] as [CGFloat]) {
            #expect(abs(value - expected) < 0.0001)
        }
        #expect(abs(EditorGeometry.zoomedOut(from: 1) - 0.8) < 1e-12)

        #expect(EditorGeometry.zoomedIn(from: 14) == 16)
        #expect(EditorGeometry.zoomedIn(from: 16) == 16)
        #expect(EditorGeometry.zoomedOut(from: 0.06) == 0.05)
        #expect(EditorGeometry.zoomedOut(from: 0.05) == 0.05)
        #expect(EditorGeometry.clamped(1000) == 16)
        #expect(EditorGeometry.clamped(-3) == 0.05)
        #expect(EditorGeometry.clamped(2) == 2)
    }

    @Test("a canvas bigger than the view stays inside it, a smaller one is in the middle")
    func constrainedOrigin() {
        let visibleSize = CGSize(width: 500, height: 400)
        let canvas = CGSize(width: 1000, height: 800)

        // Inside: untouched.
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: 120, y: 30), visibleSize: visibleSize, canvasSize: canvas)
                == CGPoint(x: 120, y: 30))
        // Past the top left corner and past the bottom right corner.
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: -10, y: -1), visibleSize: visibleSize, canvasSize: canvas)
                == CGPoint(x: 0, y: 0))
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: 5000, y: 5000), visibleSize: visibleSize, canvasSize: canvas)
                == CGPoint(x: 500, y: 400))

        // A smaller canvas: the origin is negative by half of what is left over, whatever was asked.
        let small = CGSize(width: 200, height: 100)
        let wide = CGSize(width: 600, height: 400)
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: 77, y: 33), visibleSize: wide, canvasSize: small)
                == CGPoint(x: -200, y: -150))
        // The same size: no room either way.
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: 9, y: 9), visibleSize: small, canvasSize: small) == CGPoint(x: 0, y: 0))
        // One axis bigger and the other smaller.
        #expect(
            EditorGeometry.constrainedOrigin(
                CGPoint(x: 40, y: 10), visibleSize: CGSize(width: 300, height: 500),
                canvasSize: CGSize(width: 1000, height: 100))
                == CGPoint(x: 40, y: -200))
    }

    // MARK: More than one window

    @Test(
        "the first window is where the rule puts it, and each one after it is 24 points down and right"
    )
    func cascade() {
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 923)
        let frame = CGRect(x: 100, y: 100, width: 500, height: 400)

        #expect(EditorGeometry.cascaded(frame, step: 0, in: visible) == frame)
        // Down is toward smaller y, in the geometry of AppKit.
        #expect(
            EditorGeometry.cascaded(frame, step: 1, in: visible)
                == CGRect(x: 124, y: 76, width: 500, height: 400))
        #expect(
            EditorGeometry.cascaded(frame, step: 2, in: visible)
                == CGRect(x: 148, y: 52, width: 500, height: 400))
    }

    @Test("when the next one would not fit in the visible area the windows start over")
    func cascadeWraps() {
        let visible = CGRect(x: 0, y: 0, width: 1470, height: 923)
        // 100 points of room below it, so four steps of 24 fit, and a fifth window is on the first.
        let frame = CGRect(x: 100, y: 100, width: 500, height: 400)

        #expect(
            EditorGeometry.cascaded(frame, step: 4, in: visible)
                == CGRect(x: 196, y: 4, width: 500, height: 400))
        #expect(EditorGeometry.cascaded(frame, step: 5, in: visible) == frame)
        #expect(
            EditorGeometry.cascaded(frame, step: 6, in: visible)
                == EditorGeometry.cascaded(frame, step: 1, in: visible))
    }

    @Test("the room to the right counts as well, and a window with no room does not move")
    func cascadeRoom() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        // 30 points to the right of it and plenty below: one step fits.
        let nearTheEdge = CGRect(x: 470, y: 300, width: 500, height: 400)
        #expect(
            EditorGeometry.cascaded(nearTheEdge, step: 1, in: visible)
                == CGRect(x: 494, y: 276, width: 500, height: 400))
        #expect(EditorGeometry.cascaded(nearTheEdge, step: 2, in: visible) == nearTheEdge)

        // A window as large as the visible area has no room at all.
        let filling = CGRect(x: 0, y: 0, width: 1000, height: 800)
        for step in 0..<4 {
            #expect(EditorGeometry.cascaded(filling, step: step, in: visible) == filling)
        }
        // And one that already sticks out does not move either.
        let sticking = CGRect(x: 600, y: -20, width: 500, height: 400)
        #expect(EditorGeometry.cascaded(sticking, step: 3, in: visible) == sticking)
    }
}
