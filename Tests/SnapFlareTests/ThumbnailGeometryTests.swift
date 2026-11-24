import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("ThumbnailGeometry")
struct ThumbnailGeometryTests {
    /// The examples of F-004 "位置与大小": whole displays, the widest real display, tiny images.
    @Test(
        "a screenshot is fitted into the 200 by 130 box, never enlarged, with sides of at least 56",
        arguments: [
            // A whole Retina display (2940 x 1912 pixels).
            (CGSize(width: 1470, height: 956), CGSize(width: 200, height: 130)),
            // An ultra-wide display.
            (CGSize(width: 1720, height: 720), CGSize(width: 200, height: 84)),
            // A portrait display.
            (CGSize(width: 956, height: 1470), CGSize(width: 85, height: 130)),
            // 32:9, the widest real display: exactly at the floor, not below it.
            (CGSize(width: 5120, height: 1440), CGSize(width: 200, height: 56)),
            // Small images are not enlarged, except up to the floor.
            (CGSize(width: 80, height: 40), CGSize(width: 80, height: 56)),
            (CGSize(width: 20, height: 20), CGSize(width: 56, height: 56)),
            // An extremely thin strip.
            (CGSize(width: 3000, height: 50), CGSize(width: 200, height: 56)),
            // Already inside the box.
            (CGSize(width: 150, height: 100), CGSize(width: 150, height: 100)),
        ])
    func boxSize(pointSize: CGSize, expected: CGSize) {
        #expect(ThumbnailGeometry.boxSize(for: pointSize) == expected)
    }

    @Test("the box never exceeds the limit and never gets a side below the floor")
    func boxStaysWithinLimits() {
        let sizes: [CGSize] = [
            CGSize(width: 1, height: 1), CGSize(width: 10_000, height: 10),
            CGSize(width: 10, height: 10_000), CGSize(width: 199, height: 129),
            CGSize(width: 201, height: 131), CGSize(width: 0, height: 0),
        ]
        for size in sizes {
            let box = ThumbnailGeometry.boxSize(for: size)
            #expect(box.width >= ThumbnailGeometry.minimumSide, "\(size)")
            #expect(box.height >= ThumbnailGeometry.minimumSide, "\(size)")
            #expect(box.width <= ThumbnailGeometry.maxSize.width, "\(size)")
            #expect(box.height <= ThumbnailGeometry.maxSize.height, "\(size)")
        }
    }

    @Test("the thumbnail sits 16 points from the right and bottom of the usable area")
    func placedInTheBottomRightCorner() {
        let usable = CGRect(x: 0, y: 0, width: 1512, height: 950)
        let frame = ThumbnailGeometry.frame(size: CGSize(width: 200, height: 130), in: usable)
        #expect(frame == CGRect(x: 1296, y: 16, width: 200, height: 130))
    }

    @Test("a Dock at the bottom or on the right moves the thumbnail along with the usable area")
    func followsTheUsableArea() {
        let size = CGSize(width: 200, height: 130)
        let dockAtBottom = CGRect(x: 0, y: 70, width: 1512, height: 880)
        #expect(
            ThumbnailGeometry.frame(size: size, in: dockAtBottom)
                == CGRect(x: 1296, y: 86, width: 200, height: 130))
        let dockOnRight = CGRect(x: 0, y: 0, width: 1440, height: 950)
        #expect(
            ThumbnailGeometry.frame(size: size, in: dockOnRight)
                == CGRect(x: 1224, y: 16, width: 200, height: 130))
    }

    @Test("a display left of and below the main one has negative coordinates")
    func placedOnASecondaryDisplay() {
        let usable = CGRect(x: -1920, y: -98, width: 1920, height: 1055)
        let frame = ThumbnailGeometry.frame(size: CGSize(width: 85, height: 130), in: usable)
        #expect(frame == CGRect(x: -101, y: -82, width: 85, height: 130))
    }

    @Test("the close button is drawn in the top right corner and its hit area is larger")
    func closeButton() {
        let bounds = CGRect(x: 0, y: 0, width: 200, height: 130)
        let drawn = ThumbnailGeometry.closeButtonFrame(in: bounds)
        #expect(drawn == CGRect(x: 174, y: 104, width: 20, height: 20))

        let hit = ThumbnailGeometry.closeButtonHitArea(in: bounds)
        #expect(hit == CGRect(x: 170, y: 100, width: 28, height: 28))
        #expect(hit.contains(drawn))
    }

    @Test("the hit area of the close button stays inside a small thumbnail")
    func closeButtonInASmallThumbnail() {
        let bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        let hit = ThumbnailGeometry.closeButtonHitArea(in: bounds)
        #expect(bounds.contains(hit))
        #expect(hit.maxX <= bounds.maxX)
        #expect(hit.maxY <= bounds.maxY)
    }

    @Test("a press that moves further than the threshold is a drag, a smaller one is a click")
    func dragThreshold() {
        let start = CGPoint(x: 100, y: 50)
        #expect(!ThumbnailGeometry.isDrag(from: start, to: start))
        #expect(!ThumbnailGeometry.isDrag(from: start, to: CGPoint(x: 103, y: 50)))
        #expect(!ThumbnailGeometry.isDrag(from: start, to: CGPoint(x: 104, y: 50)))
        #expect(ThumbnailGeometry.isDrag(from: start, to: CGPoint(x: 105, y: 50)))
        #expect(ThumbnailGeometry.isDrag(from: start, to: CGPoint(x: 100, y: 44)))
        #expect(ThumbnailGeometry.isDrag(from: start, to: CGPoint(x: 103, y: 53)))
    }

    @Test(
        "the hint to click to edit needs 120 × 80 points, or it runs into the badge or the button")
    func editHint() {
        #expect(ThumbnailGeometry.showsEditHint(in: CGSize(width: 200, height: 130)))
        #expect(ThumbnailGeometry.showsEditHint(in: CGSize(width: 120, height: 80)))
        #expect(!ThumbnailGeometry.showsEditHint(in: CGSize(width: 119, height: 130)))
        #expect(!ThumbnailGeometry.showsEditHint(in: CGSize(width: 200, height: 79)))
        // The widest thumbnail is 56 points high, and the smallest one is 56 × 56.
        #expect(!ThumbnailGeometry.showsEditHint(in: CGSize(width: 200, height: 56)))
        #expect(!ThumbnailGeometry.showsEditHint(in: CGSize(width: 56, height: 56)))
    }
}
