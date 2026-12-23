import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("MagnifierPlacement")
struct MagnifierPlacementTests {
    private let card = MagnifierPlacement.cardSize  // 133 × 278
    private let gap = MagnifierPlacement.gap  // 12
    private let display = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    // AppKit y-up: small y = visually near the bottom of the screen.
    // Preferred placement is lower-left; the card flips when it would go off-screen.

    // Near the bottom-left → no room below or to the left → card goes upperRight.
    private let nearBottomLeft = CGPoint(x: 100, y: 100)
    // Near the bottom-right → no room below, lowerLeft fits (left of cursor, up slightly).
    // But lowerLeft needs y - gap - cardH > 0: 100 - 12 - 278 = -190 < 0 → try lowerRight
    // → 100 + 12 = 112 (y) which is also negative → upperLeft fits.
    private let nearBottomRight = CGPoint(x: 2460, y: 100)
    // Near the top-left → no room to the left, lowerRight fits (right, below).
    private let nearTopLeft = CGPoint(x: 100, y: 1300)
    // Near the top-right → lowerLeft fits first (preferred when room exists).
    private let nearTopRight = CGPoint(x: 2460, y: 1300)

    // MARK: - Preferred placements

    @Test("cursor near bottom-left → card placed upperRight of cursor")
    func upperRight() {
        let cursor = nearBottomLeft
        let frame = MagnifierPlacement.frame(for: cursor, on: display)
        // Card sits to the right of the cursor.
        #expect(frame.minX >= cursor.x + gap - 1)
        // Card bottom is at or above the cursor (minY >= cursor.y in AppKit y-up).
        #expect(frame.minY >= cursor.y - 1)
    }

    @Test("cursor near bottom-right → card placed upperLeft of cursor")
    func upperLeft() {
        let cursor = nearBottomRight
        let frame = MagnifierPlacement.frame(for: cursor, on: display)
        // Card sits to the left of the cursor.
        #expect(frame.maxX <= cursor.x - gap + 1)
        // Card bottom is at or above the cursor.
        #expect(frame.minY >= cursor.y - 1)
    }

    @Test("cursor near top-left → card placed lowerRight of cursor")
    func lowerRight() {
        let cursor = nearTopLeft
        let frame = MagnifierPlacement.frame(for: cursor, on: display)
        // Card sits to the right of the cursor.
        #expect(frame.minX >= cursor.x + gap - 1)
        // Card top is at or below the cursor (maxY <= cursor.y in AppKit y-up).
        #expect(frame.maxY <= cursor.y - gap + 1)
    }

    @Test("cursor near top-right → card placed lowerLeft of cursor (preferred)")
    func lowerLeft() {
        let cursor = nearTopRight
        let frame = MagnifierPlacement.frame(for: cursor, on: display)
        // Card sits to the left of the cursor.
        #expect(frame.maxX <= cursor.x - gap + 1)
        // Card top is at or below the cursor.
        #expect(frame.maxY <= cursor.y - gap + 1)
    }

    // MARK: - Bounds

    @Test("the returned frame always fits inside the display bounds")
    func alwaysFitsInsideDisplay() {
        let cursors = [
            CGPoint(x: 10, y: 10), CGPoint(x: 10, y: 1430), CGPoint(x: 2550, y: 10),
            CGPoint(x: 2550, y: 1430), CGPoint(x: 1280, y: 720),
        ]
        for cursor in cursors {
            let frame = MagnifierPlacement.frame(for: cursor, on: display)
            #expect(
                display.contains(frame),
                "cursor \(cursor): card \(frame) is outside display \(display)")
        }
    }

    @Test("cardSize is 133 × 278")
    func cardSize() {
        #expect(MagnifierPlacement.cardSize == CGSize(width: 133, height: 278))
    }
}
