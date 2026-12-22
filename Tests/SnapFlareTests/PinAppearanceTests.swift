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

    @Test("the border shows on a pin the pointer is over, also while it is moved, but not dragged")
    func borderShows() {
        #expect(!PinLook().showsBorder)
        #expect(PinLook(isHovering: true).showsBorder)
        #expect(PinLook(isHovering: true, isMoving: true).showsBorder)
        #expect(!PinLook(isHovering: true, isDragSource: true).showsBorder)
        #expect(!PinLook(percent: 75, showsDropBadge: true).showsBorder)
    }

    @Test("a corner or an edge lights up while the pointer is over it, if the border shows")
    func zoneShows() {
        for zone in [PinControls.Target.corner(.bottomRight), .edge(.left), .edge(.top)] {
            #expect(PinLook(isHovering: true, zone: zone).showsZone, "\(zone)")
            #expect(!PinLook(isHovering: true).showsZone)
            #expect(!PinLook(zone: zone).showsZone, "\(zone)")
            #expect(!PinLook(isHovering: true, isDragSource: true, zone: zone).showsZone, "\(zone)")
        }
        // Only what resizes lights up.
        #expect(!PinLook(isHovering: true, zone: .unpin).showsZone)
        #expect(!PinLook(isHovering: true, zone: .dragHandle).showsZone)
        #expect(!PinLook(isHovering: true, zone: .body).showsZone)
    }

    @Test("the capsule says 75%, and 75% × 50% for a picture that is stretched")
    func percentText() {
        #expect(PinAppearance.percentText(width: 75, height: nil) == "75%")
        #expect(PinAppearance.percentText(width: 150, height: 50) == "150% × 50%")
        #expect(PinAppearance.percentText(width: 5, height: 1200) == "5% × 1200%")
    }

    @Test("the cross on the unpin button is 16 points on the large button and 14 on the small one")
    func unpinGlyphSize() {
        #expect(PinAppearance.unpinGlyphSize(forDiameter: PinControls.unpinDiameter) == 16)
        #expect(PinAppearance.unpinGlyphSize(forDiameter: PinControls.compactButtonDiameter) == 14)
    }
}
