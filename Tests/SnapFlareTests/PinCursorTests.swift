import AppKit
import Testing

@testable import SnapFlare

@Suite("PinCursor")
struct PinCursorTests {
    @Test("the cursor follows what is under the pointer")
    func overATarget() {
        #expect(PinCursor.cursor(over: .unpin, isMoving: false) == .arrow)
        #expect(PinCursor.cursor(over: .body, isMoving: false) == .openHand)
        #expect(PinCursor.cursor(over: .dragHandle, isMoving: false) == .openHand)
        for corner in PinGeometry.Corner.allCases {
            #expect(PinCursor.cursor(over: .corner(corner), isMoving: false) == .resize(corner))
        }
        for edge in PinGeometry.Edge.allCases {
            #expect(PinCursor.cursor(over: .edge(edge), isMoving: false) == .resizeEdge(edge))
        }
    }

    @Test("a pin that is being moved shows the closed hand, wherever the pointer is")
    func whileMoving() {
        let targets: [PinControls.Target] = [
            .unpin, .dragHandle, .body, .corner(.topLeft), .corner(.bottomRight), .edge(.left),
            .edge(.top),
        ]
        for target in targets {
            #expect(PinCursor.cursor(over: target, isMoving: true) == .closedHand)
        }
    }

    @Test("each cursor is the system cursor it is named after")
    func systemCursors() {
        // Compared first and reported as a flag: describing an `NSCursor` in a failure message
        // takes the test process down when there is no window server. For the same reason the
        // hands are not told from the arrow: without a window server they may be the very same
        // object. How the cursors look is for the L4 steps.
        let arrow = PinCursor.arrow.nsCursor === NSCursor.arrow
        let openHand = PinCursor.openHand.nsCursor === NSCursor.openHand
        let closedHand = PinCursor.closedHand.nsCursor === NSCursor.closedHand
        #expect(arrow)
        #expect(openHand)
        #expect(closedHand)
        // The corners only have to be made without a crash, which the system cursors can do
        // when they are asked for in a process with no window server.
        for corner in PinGeometry.Corner.allCases {
            _ = PinCursor.resize(corner).nsCursor
        }
        for edge in PinGeometry.Edge.allCases {
            _ = PinCursor.resizeEdge(edge).nsCursor
        }
    }
}
