import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("PinControls")
struct PinControlsTests {
    private static let full = CGRect(x: 0, y: 0, width: 200, height: 130)
    private static let compact = CGRect(x: 0, y: 0, width: 100, height: 60)

    // MARK: Modes

    @Test(
        "the controls shrink with the pin: full from 120 × 80, none below 28 on the short side",
        arguments: [
            (CGSize(width: 200, height: 130), PinControls.Mode.full),
            (CGSize(width: 120, height: 80), .full),
            (CGSize(width: 119, height: 200), .compact),
            (CGSize(width: 400, height: 79), .compact),
            (CGSize(width: 64, height: 64), .compact),
            (CGSize(width: 28, height: 28), .compact),
            (CGSize(width: 1512, height: 25), .none),
            (CGSize(width: 27, height: 500), .none),
        ])
    func mode(size: CGSize, expected: PinControls.Mode) {
        #expect(PinControls.mode(for: size) == expected)
    }

    // MARK: Layout

    @Test("a full pin has a 24 point unpin button 8 points from the top and right")
    func fullUnpinButton() {
        #expect(
            PinControls.unpinFrame(in: Self.full) == CGRect(x: 168, y: 98, width: 24, height: 24))
    }

    @Test("a full pin has the drag handle, 84 × 24, in the middle of the bottom edge, 8 up")
    func fullDragHandle() {
        #expect(
            PinControls.dragHandleFrame(in: Self.full)
                == CGRect(x: 58, y: 8, width: 84, height: 24))
        // At the smallest full size, it still fits between the corners and below the button.
        let smallest = CGRect(x: 0, y: 0, width: 120, height: 80)
        let handle = PinControls.dragHandleFrame(in: smallest)!
        let unpin = PinControls.unpinFrame(in: smallest)!
        #expect(handle == CGRect(x: 18, y: 8, width: 84, height: 24))
        #expect(!handle.intersects(unpin))
        for corner in PinGeometry.Corner.allCases {
            #expect(!handle.intersects(PinControls.cornerHitArea(corner, in: smallest)))
        }
    }

    @Test("the corners of a full pin have 14 point hit areas")
    func fullCorners() {
        let areas = PinGeometry.Corner.allCases.map { PinControls.cornerHitArea($0, in: Self.full) }
        #expect(areas[0] == CGRect(x: 0, y: 116, width: 14, height: 14))
        #expect(areas[1] == CGRect(x: 186, y: 116, width: 14, height: 14))
        #expect(areas[2] == CGRect(x: 0, y: 0, width: 14, height: 14))
        #expect(areas[3] == CGRect(x: 186, y: 0, width: 14, height: 14))
    }

    @Test("the edges of a full pin have 8 point hit areas between the corners")
    func fullEdges() {
        #expect(
            PinControls.edgeHitArea(.left, in: Self.full)
                == CGRect(x: 0, y: 14, width: 8, height: 102))
        #expect(
            PinControls.edgeHitArea(.right, in: Self.full)
                == CGRect(x: 192, y: 14, width: 8, height: 102))
        #expect(
            PinControls.edgeHitArea(.bottom, in: Self.full)
                == CGRect(x: 14, y: 0, width: 172, height: 8))
        #expect(
            PinControls.edgeHitArea(.top, in: Self.full)
                == CGRect(x: 14, y: 122, width: 172, height: 8))
        // A compact pin has them 6 points thick, between its 10 point corners.
        #expect(
            PinControls.edgeHitArea(.left, in: Self.compact)
                == CGRect(x: 0, y: 10, width: 6, height: 40))
        #expect(
            PinControls.edgeHitArea(.top, in: Self.compact)
                == CGRect(x: 10, y: 54, width: 80, height: 6))
    }

    @Test("a corner or an edge that resizes lights up where a press on it would take hold")
    func zoneFrames() {
        for corner in PinGeometry.Corner.allCases {
            #expect(
                PinControls.zoneFrame(.corner(corner), in: Self.full)
                    == PinControls.cornerHitArea(corner, in: Self.full))
            #expect(
                PinControls.zoneFrame(.corner(corner), in: Self.compact)
                    == PinControls.cornerHitArea(corner, in: Self.compact))
        }
        for edge in PinGeometry.Edge.allCases {
            #expect(
                PinControls.zoneFrame(.edge(edge), in: Self.full)
                    == PinControls.edgeHitArea(edge, in: Self.full))
            #expect(
                PinControls.zoneFrame(.edge(edge), in: Self.compact)
                    == PinControls.edgeHitArea(edge, in: Self.compact))
            #expect(PinControls.Target.edge(edge).resizes)
        }
        // The buttons, the handle and the picture are not zones of the border.
        for target in [PinControls.Target.unpin, .dragHandle, .body] {
            #expect(PinControls.zoneFrame(target, in: Self.full) == nil)
            #expect(!target.resizes)
        }
        #expect(PinControls.Target.corner(.topLeft).resizes)
    }

    @Test("a compact pin has a 20 point unpin button and a 20 point handle, 4 points from the edge")
    func compactButtons() {
        #expect(
            PinControls.unpinFrame(in: Self.compact) == CGRect(x: 76, y: 36, width: 20, height: 20))
        #expect(
            PinControls.dragHandleFrame(in: Self.compact)
                == CGRect(x: 76, y: 4, width: 20, height: 20))
        #expect(
            PinControls.cornerHitArea(.topLeft, in: Self.compact)
                == CGRect(x: 0, y: 50, width: 10, height: 10))
    }

    @Test("a compact pin too short for the two buttons one above the other has them side by side")
    func shortCompactPins() {
        // Exactly tall enough: 4 + 20 + 4 + 20 + 4.
        let stacked = CGRect(x: 0, y: 0, width: 100, height: 52)
        #expect(
            PinControls.dragHandleFrame(in: stacked) == CGRect(x: 76, y: 4, width: 20, height: 20))
        #expect(
            PinControls.unpinFrame(in: stacked) == CGRect(x: 76, y: 28, width: 20, height: 20))
        // A point shorter: the handle is to the left of the unpin button, in the same row.
        let strip = CGRect(x: 0, y: 0, width: 240, height: 28)
        #expect(PinControls.unpinFrame(in: strip) == CGRect(x: 216, y: 4, width: 20, height: 20))
        #expect(
            PinControls.dragHandleFrame(in: strip) == CGRect(x: 192, y: 4, width: 20, height: 20))
        let almost = CGRect(x: 0, y: 0, width: 100, height: 51)
        #expect(
            PinControls.dragHandleFrame(in: almost) == CGRect(x: 52, y: 27, width: 20, height: 20))
        // Not even that wide: only the unpin button, which a pin must have.
        let tiny = CGRect(x: 0, y: 0, width: 40, height: 40)
        #expect(PinControls.unpinFrame(in: tiny) != nil)
        #expect(PinControls.dragHandleFrame(in: tiny) == nil)
        // Tall enough but narrow: one above the other.
        let narrow = CGRect(x: 0, y: 0, width: 30, height: 200)
        #expect(PinControls.dragHandleFrame(in: narrow) != nil)
    }

    @Test("the two buttons of a compact pin never overlap each other, at any size")
    func compactButtonsDoNotOverlap() {
        for width in stride(from: 28.0, through: 130.0, by: 3.0) {
            for height in stride(from: 28.0, through: 119.0, by: 3.0) {
                let bounds = CGRect(x: 0, y: 0, width: width, height: height)
                guard PinControls.mode(for: bounds.size) == .compact,
                    let unpin = PinControls.unpinFrame(in: bounds),
                    let handle = PinControls.dragHandleFrame(in: bounds)
                else { continue }
                #expect(!unpin.intersects(handle), "\(bounds.size)")
                #expect(bounds.contains(unpin) && bounds.contains(handle), "\(bounds.size)")
            }
        }
    }

    @Test("a pin too thin for buttons has none, and its corners and edges still resize")
    func noButtons() {
        let strip = CGRect(x: 0, y: 0, width: 1512, height: 25)
        #expect(PinControls.unpinFrame(in: strip) == nil)
        #expect(PinControls.dragHandleFrame(in: strip) == nil)
        #expect(PinControls.target(at: CGPoint(x: 1505, y: 20), in: strip) == .corner(.topRight))
        #expect(PinControls.target(at: CGPoint(x: 700, y: 22), in: strip) == .edge(.top))
        #expect(PinControls.target(at: CGPoint(x: 700, y: 3), in: strip) == .edge(.bottom))
        #expect(PinControls.target(at: CGPoint(x: 3, y: 12), in: strip) == .edge(.left))
        #expect(PinControls.target(at: CGPoint(x: 700, y: 12), in: strip) == .body)
    }

    @Test("the hit areas of the corners never overlap, whatever the size of the pin")
    func cornersDoNotOverlap() {
        let sizes = [
            CGSize(width: 12, height: 40), CGSize(width: 1512, height: 25),
            CGSize(width: 64, height: 64), CGSize(width: 200, height: 130),
            CGSize(width: 14, height: 14),
        ]
        for size in sizes {
            let bounds = CGRect(origin: .zero, size: size)
            let areas = PinGeometry.Corner.allCases.map {
                PinControls.cornerHitArea($0, in: bounds)
            }
            for (index, area) in areas.enumerated() {
                #expect(bounds.contains(area), "\(size)")
                for other in areas[(index + 1)...] {
                    let overlap = area.intersection(other)
                    #expect(overlap.isNull || overlap.width == 0 || overlap.height == 0, "\(size)")
                }
            }
        }
    }

    @Test("the hit areas of the edges and of the corners never overlap, whatever the size")
    func edgesDoNotOverlap() {
        let sizes = [
            CGSize(width: 12, height: 40), CGSize(width: 1512, height: 25),
            CGSize(width: 64, height: 64), CGSize(width: 200, height: 130),
            CGSize(width: 14, height: 14), CGSize(width: 30, height: 28),
            CGSize(width: 120, height: 80), CGSize(width: 119, height: 79),
        ]
        for size in sizes {
            let bounds = CGRect(origin: .zero, size: size)
            let areas =
                PinGeometry.Corner.allCases.map { PinControls.cornerHitArea($0, in: bounds) }
                + PinGeometry.Edge.allCases.map { PinControls.edgeHitArea($0, in: bounds) }
            for (index, area) in areas.enumerated() {
                #expect(bounds.contains(area), "\(size) \(index)")
                for other in areas[(index + 1)...] {
                    let overlap = area.intersection(other)
                    #expect(
                        overlap.isNull || overlap.width == 0 || overlap.height == 0,
                        "\(size) \(index)")
                }
            }
        }
    }

    // MARK: Hit testing

    @Test("the priority is the unpin button, the drag handle, a corner, an edge, the picture")
    func hitPriority() {
        let bounds = Self.full
        // The unpin button and the top-right corner overlap by 6 × 6 points: the button wins.
        #expect(PinControls.target(at: CGPoint(x: 188, y: 118), in: bounds) == .unpin)
        #expect(PinControls.target(at: CGPoint(x: 180, y: 110), in: bounds) == .unpin)
        // The rest of the corner area is the corner.
        #expect(PinControls.target(at: CGPoint(x: 196, y: 126), in: bounds) == .corner(.topRight))
        #expect(PinControls.target(at: CGPoint(x: 5, y: 125), in: bounds) == .corner(.topLeft))
        #expect(PinControls.target(at: CGPoint(x: 5, y: 5), in: bounds) == .corner(.bottomLeft))
        #expect(PinControls.target(at: CGPoint(x: 195, y: 5), in: bounds) == .corner(.bottomRight))
        #expect(PinControls.target(at: CGPoint(x: 100, y: 20), in: bounds) == .dragHandle)
        #expect(PinControls.target(at: CGPoint(x: 100, y: 70), in: bounds) == .body)
        // Beside the handle, below the button: the picture.
        #expect(PinControls.target(at: CGPoint(x: 150, y: 20), in: bounds) == .body)
    }

    @Test("an edge is hit between the corners, and the buttons and the picture start inside it")
    func hitEdges() {
        let bounds = Self.full
        #expect(PinControls.target(at: CGPoint(x: 3, y: 65), in: bounds) == .edge(.left))
        #expect(PinControls.target(at: CGPoint(x: 197, y: 65), in: bounds) == .edge(.right))
        #expect(PinControls.target(at: CGPoint(x: 100, y: 127), in: bounds) == .edge(.top))
        #expect(PinControls.target(at: CGPoint(x: 100, y: 3), in: bounds) == .edge(.bottom))
        // Where the edge meets a corner, the corner has it.
        #expect(PinControls.target(at: CGPoint(x: 3, y: 120), in: bounds) == .corner(.topLeft))
        #expect(PinControls.target(at: CGPoint(x: 3, y: 100), in: bounds) == .edge(.left))
        // The picture starts 8 points in.
        #expect(PinControls.target(at: CGPoint(x: 7.9, y: 65), in: bounds) == .edge(.left))
        #expect(PinControls.target(at: CGPoint(x: 8, y: 65), in: bounds) == .body)
        // The unpin button and the handle are 8 points in, so they do not touch the edges.
        #expect(PinControls.target(at: CGPoint(x: 180, y: 121), in: bounds) == .unpin)
        #expect(PinControls.target(at: CGPoint(x: 180, y: 125), in: bounds) == .edge(.top))
        #expect(PinControls.target(at: CGPoint(x: 100, y: 8), in: bounds) == .dragHandle)
        #expect(PinControls.target(at: CGPoint(x: 100, y: 7), in: bounds) == .edge(.bottom))
    }

    @Test("in a compact pin the handle takes the corner it sits on, and the corners are small")
    func hitPriorityInACompactPin() {
        let bounds = Self.compact
        #expect(PinControls.target(at: CGPoint(x: 90, y: 8), in: bounds) == .dragHandle)
        #expect(PinControls.target(at: CGPoint(x: 98, y: 2), in: bounds) == .corner(.bottomRight))
        #expect(PinControls.target(at: CGPoint(x: 90, y: 50), in: bounds) == .unpin)
        #expect(PinControls.target(at: CGPoint(x: 3, y: 3), in: bounds) == .corner(.bottomLeft))
        #expect(PinControls.target(at: CGPoint(x: 12, y: 12), in: bounds) == .body)
        // The edges are 6 points thick, and the buttons, 4 points in, take what they overlap.
        #expect(PinControls.target(at: CGPoint(x: 3, y: 30), in: bounds) == .edge(.left))
        #expect(PinControls.target(at: CGPoint(x: 50, y: 57), in: bounds) == .edge(.top))
        #expect(PinControls.target(at: CGPoint(x: 50, y: 3), in: bounds) == .edge(.bottom))
        #expect(PinControls.target(at: CGPoint(x: 86, y: 55), in: bounds) == .unpin)
        #expect(PinControls.target(at: CGPoint(x: 86, y: 5), in: bounds) == .dragHandle)
    }

    // MARK: Capsule and badge

    @Test("the percentage is shown from 80 points of width, two of them from 120")
    func percentCapsule() {
        #expect(PinControls.showsPercent(inWidth: 80))
        #expect(PinControls.showsPercent(inWidth: 605))
        #expect(!PinControls.showsPercent(inWidth: 79.9))
        #expect(PinControls.showsPercent(inWidth: 120, isStretched: true))
        #expect(!PinControls.showsPercent(inWidth: 119.9, isStretched: true))
    }

    @Test("the dragged-out badge has words on a wide full pin, and only the check elsewhere")
    func droppedBadgeStyle() {
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 605, height: 393)) == .text)
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 160, height: 80)) == .text)
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 159, height: 200)) == .checkOnly)
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 120, height: 80)) == .checkOnly)
        // Compact: only the check, however wide.
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 600, height: 79)) == .checkOnly)
        #expect(PinControls.droppedBadgeStyle(for: CGSize(width: 1512, height: 25)) == nil)
    }

    @Test("buttons and badge keep 8 points from the edge on a full pin and 4 on a compact one")
    func edgeInset() {
        #expect(PinControls.edgeInset(for: CGSize(width: 200, height: 130)) == 8)
        #expect(PinControls.edgeInset(for: CGSize(width: 100, height: 60)) == 4)
    }

    // MARK: Dragging out

    @Test("the picture that follows the pointer is at most 240 points on its long side")
    func dragImageSize() {
        let large = PinControls.dragImageSize(for: CGSize(width: 605, height: 393))
        #expect(abs(large.width - 240) < 1e-9)
        #expect(abs(large.height - 393.0 * 240.0 / 605.0) < 1e-9)
        let tall = PinControls.dragImageSize(for: CGSize(width: 300, height: 1200))
        #expect(abs(tall.height - 240) < 1e-9)
        #expect(abs(tall.width - 60) < 1e-9)
        // Never enlarged.
        #expect(
            PinControls.dragImageSize(for: CGSize(width: 100, height: 60))
                == CGSize(width: 100, height: 60))
        #expect(
            PinControls.dragImageSize(for: CGSize(width: 240, height: 100))
                == CGSize(width: 240, height: 100))
    }

    @Test(
        "from the handle the picture is centered on the pointer, from the picture it is held at the press"
    )
    func dragImageFrame() {
        let size = CGSize(width: 240, height: 150)
        let handle = PinControls.dragImageFrame(
            size: size, pointer: CGPoint(x: 200, y: 100), holding: PinControls.handleGrip)
        #expect(handle == CGRect(x: 80, y: 25, width: 240, height: 150))

        // Pressed a quarter from the left and 80% up the pin: the same place on the small picture.
        let grip = PinControls.grip(
            at: CGPoint(x: 150, y: 104), in: CGRect(x: 0, y: 0, width: 600, height: 130))
        #expect(grip == CGPoint(x: 0.25, y: 0.8))
        let held = PinControls.dragImageFrame(
            size: size, pointer: CGPoint(x: 200, y: 100), holding: grip)
        #expect(held == CGRect(x: 140, y: -20, width: 240, height: 150))

        // A press outside the pin is held at the nearest edge.
        let outside = PinControls.grip(
            at: CGPoint(x: -20, y: 500), in: CGRect(x: 0, y: 0, width: 600, height: 130))
        #expect(outside == CGPoint(x: 0, y: 1))
    }
}
