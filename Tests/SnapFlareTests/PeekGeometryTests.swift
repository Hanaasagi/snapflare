import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PeekGeometry")
struct PeekGeometryTests {
    /// A laptop screen: the menu bar takes the top, the drawer stands at the bottom, centered on
    /// the screen. Above the drawer the free part is 1470 × 756, and 1422 × 708 inside the margin.
    private let visible = CGRect(x: 0, y: 0, width: 1470, height: 932)
    private let drawer = CGRect(x: 135, y: 16, width: 1200, height: 160)

    private func layout(
        _ width: CGFloat, _ height: CGFloat, visible: CGRect? = nil, drawer: CGRect? = nil
    ) -> PeekGeometry.Layout {
        PeekGeometry.layout(
            picture: CGSize(width: width, height: height), visible: visible ?? self.visible,
            drawer: drawer ?? self.drawer)
    }

    // MARK: - Whole pictures

    @Test("a picture that fits is shown at its actual size, centered above the drawer")
    func fits() {
        let result = layout(400, 300)

        #expect(result.content == CGSize(width: 400, height: 300))
        #expect(result.frame == CGRect(x: 535, y: 404, width: 400, height: 300))
        #expect(result.scrollAxis == nil)
    }

    @Test("a picture larger than the free space is shrunk to fit, in its own shape")
    func shrinksToFit() {
        // 3024 × 1964 pixels at 2x: it is 1512 × 982 points, and the free height is 708.
        let result = layout(1512, 982)

        #expect(result.content == CGSize(width: 1090, height: 708))
        #expect(result.frame.size == result.content)
        #expect(result.frame.minY == 200)
        #expect(result.scrollAxis == nil)
    }

    @Test("a picture is never enlarged, and a window is never smaller than 160 by 96")
    func neverEnlarged() {
        let result = layout(50, 30)

        #expect(result.content == CGSize(width: 50, height: 30))
        #expect(result.frame.size == CGSize(width: 160, height: 96))
        #expect(result.scrollAxis == nil)
        // The window stands where a window of that size would stand.
        #expect(result.frame.midX == drawer.midX)
        #expect(result.frame.midY == 554)
    }

    @Test("a picture with no size gets the smallest window and nothing to draw")
    func emptyPicture() {
        for size in [CGSize.zero, CGSize(width: 0, height: 400), CGSize(width: 400, height: 0)] {
            let result = PeekGeometry.layout(picture: size, visible: visible, drawer: drawer)

            #expect(result.frame.size == PeekGeometry.minimumSize)
            #expect(result.content == .zero)
            #expect(result.scrollAxis == nil)
        }
    }

    // MARK: - Long pictures

    @Test("a picture much longer than the free space scrolls, at the size its width allows")
    func tallScrolls() {
        // A scrolling capture of 1200 × 10000 pixels at 2x.
        let result = layout(600, 5000)

        #expect(result.content == CGSize(width: 600, height: 5000))
        #expect(result.frame.size == CGSize(width: 600, height: 708))
        #expect(result.scrollAxis == .vertical)
        #expect(result.frame.minY == 200)
    }

    @Test("a long picture wider than the free space is brought to its width first")
    func tallAndWideScrolls() {
        let result = layout(4000, 20000)

        #expect(result.content == CGSize(width: 1422, height: 7110))
        #expect(result.frame.size == CGSize(width: 1422, height: 708))
        #expect(result.scrollAxis == .vertical)
    }

    @Test("a very wide picture scrolls sideways")
    func wideScrolls() {
        let result = layout(12000, 400)

        #expect(result.content == CGSize(width: 12000, height: 400))
        #expect(result.frame.size == CGSize(width: 1422, height: 400))
        #expect(result.scrollAxis == .horizontal)
    }

    @Test("a long narrow picture keeps the smallest width of the window and stands in its middle")
    func narrowScrolls() {
        let result = layout(100, 3000)

        #expect(result.content == CGSize(width: 100, height: 3000))
        #expect(result.frame.size == CGSize(width: 160, height: 708))
        #expect(result.scrollAxis == .vertical)
    }

    @Test("twice the free height is still shrunk to fit, and a little more is scrolled")
    func shrinkLimitIsHalf() {
        // The free height is 708 and the picture is 600 wide: at 1416 it is shrunk to half.
        let shrunk = layout(600, 1416)
        let scrolled = layout(600, 1417)

        #expect(shrunk.content == CGSize(width: 300, height: 708))
        #expect(shrunk.scrollAxis == nil)
        #expect(scrolled.content == CGSize(width: 600, height: 1417))
        #expect(scrolled.scrollAxis == .vertical)
    }

    // MARK: - Where the free space is

    @Test("the free space is the largest part the drawer leaves: below it, when it is at the top")
    func belowTheDrawer() {
        let top = CGRect(x: 135, y: 756, width: 1200, height: 160)

        let result = layout(400, 300, drawer: top)

        // Below the drawer is 0 to 756, 24 to 732 inside the margin: its middle is 378.
        #expect(result.frame == CGRect(x: 535, y: 228, width: 400, height: 300))
    }

    @Test("beside a drawer that stands at the side, the preview is in the middle of the space")
    func besideTheDrawer() {
        let side = CGRect(x: 16, y: 100, width: 180, height: 700)

        let result = layout(400, 300, drawer: side)

        // To the right of the drawer: 196 to 1470, 220 to 1446 inside the margin, and 0 to 932.
        #expect(result.frame == CGRect(x: 633, y: 316, width: 400, height: 300))
    }

    @Test("above the drawer the window is on its middle line, wherever the drawer stands")
    func onTheMiddleLine() {
        // A drawer that is narrower than the screen, and not in the middle of it.
        let left = CGRect(x: 100, y: 40, width: 600, height: 160)

        let result = layout(400, 300, drawer: left)

        // Above the drawer is 200 to 932, 224 to 908 inside the margin: its middle is 566.
        #expect(result.frame == CGRect(x: 200, y: 416, width: 400, height: 300))
        #expect(result.frame.midX == left.midX)
    }

    @Test("a window that does not fit on the middle line of the drawer moves in")
    func movesIn() {
        // The Dock is on the left and takes 80 points, so the free space is 104 to 1446 wide.
        let docked = CGRect(x: 80, y: 0, width: 1390, height: 932)

        let result = layout(1342, 200, visible: docked)

        #expect(result.frame.width == 1342)
        #expect(result.frame.minX == 104)
    }

    @Test("with no room at all the window is the smallest one, and still on the screen")
    func noRoom() {
        let small = CGRect(x: 0, y: 0, width: 300, height: 300)
        let taken = CGRect(x: 10, y: 10, width: 280, height: 260)

        let result = layout(800, 600, visible: small, drawer: taken)

        #expect(result.frame.size == PeekGeometry.minimumSize)
        #expect(small.contains(result.frame))
    }

    // MARK: - Whatever the picture

    @Test("the window is always on the screen and clear of the drawer, and nothing is enlarged")
    func invariants() {
        let sizes: [CGSize] = [
            CGSize(width: 1, height: 1), CGSize(width: 90, height: 40),
            CGSize(width: 400, height: 300), CGSize(width: 1512, height: 982),
            CGSize(width: 3008, height: 1692),
            CGSize(width: 600, height: 5000), CGSize(width: 1333, height: 15000),
            CGSize(width: 12000, height: 400), CGSize(width: 30000, height: 30000),
        ]

        for picture in sizes {
            let result = PeekGeometry.layout(picture: picture, visible: visible, drawer: drawer)

            #expect(visible.contains(result.frame), "\(picture)")
            #expect(!result.frame.intersects(drawer), "\(picture)")
            #expect(result.content.width <= picture.width, "\(picture)")
            #expect(result.content.height <= picture.height, "\(picture)")
            // What is drawn is in proportion to the picture, to a point.
            let wide = result.content.width / result.content.height
            #expect(abs(wide - picture.width / picture.height) < 0.01 * wide + 0.02, "\(picture)")
        }
    }
}
