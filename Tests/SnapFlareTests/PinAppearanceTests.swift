import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PinAppearance")
struct PinAppearanceTests {
    @Test("a pin has rounded corners like the thumbnail, less on a pin too small for them")
    func cornerRadius() {
        #expect(PinAppearance.cornerRadius(for: CGSize(width: 600, height: 400)) == 10)
        #expect(PinAppearance.cornerRadius(for: CGSize(width: 64, height: 28)) == 10)
        #expect(PinAppearance.cornerRadius(for: CGSize(width: 1512, height: 25)) == 10)
        #expect(PinAppearance.cornerRadius(for: CGSize(width: 40, height: 16)) == 8)
        #expect(PinAppearance.cornerRadius(for: CGSize(width: 12, height: 12)) == 6)
    }

    @Test("a rect that follows AppKit is turned over to follow SwiftUI, whose origin is on top")
    func flipping() {
        let size = CGSize(width: 200, height: 100)
        // The unpin button is in the top-right corner for AppKit, and for SwiftUI too.
        #expect(
            PinAppearance.flipped(CGRect(x: 168, y: 68, width: 24, height: 24), in: size)
                == CGRect(x: 168, y: 8, width: 24, height: 24))
        // The handle is on the bottom edge.
        #expect(
            PinAppearance.flipped(CGRect(x: 60, y: 8, width: 80, height: 24), in: size)
                == CGRect(x: 60, y: 68, width: 80, height: 24))
        // Turning over twice gives the rect back.
        let rect = CGRect(x: 3, y: 7, width: 11, height: 13)
        #expect(
            PinAppearance.flipped(PinAppearance.flipped(rect, in: size), in: size) == rect)
    }

    @Test(
        "the controls show on a pin the pointer is over, unless the pin is being moved or dragged")
    func controlsShow() {
        #expect(!PinLook().showsControls)
        #expect(PinLook(isHovering: true).showsControls)
        #expect(!PinLook(isHovering: true, isMoving: true).showsControls)
        #expect(!PinLook(isHovering: true, isDragSource: true).showsControls)
        // The badge and the percentage are not controls, and show with or without them.
        #expect(!PinLook(percent: 75, showsDropBadge: true).showsControls)
    }

    @Test("the mark in a corner is placed inside the hit area and on the side of the corner")
    func cornerMarkPlacement() {
        let size = CGSize(width: 200, height: 100)
        let expected: [PinGeometry.Corner: CGRect] = [
            .topLeft: CGRect(x: 4, y: 4, width: 10, height: 10),
            .topRight: CGRect(x: 186, y: 4, width: 10, height: 10),
            .bottomLeft: CGRect(x: 4, y: 86, width: 10, height: 10),
            .bottomRight: CGRect(x: 186, y: 86, width: 10, height: 10),
        ]
        for corner in PinGeometry.Corner.allCases {
            let frame = PinAppearance.cornerMarkFrame(corner, in: size)
            #expect(frame == expected[corner], "\(corner)")
            // Inside the area where a press resizes the pin, in the same coordinates.
            let area = PinAppearance.flipped(
                PinControls.cornerHitArea(corner, in: CGRect(origin: .zero, size: size)), in: size)
            #expect(frame.map { area.contains($0) } == true, "\(corner)")
        }
        // Only a full pin has the marks.
        #expect(PinAppearance.cornerMarkFrame(.topLeft, in: CGSize(width: 100, height: 60)) == nil)
    }
}
