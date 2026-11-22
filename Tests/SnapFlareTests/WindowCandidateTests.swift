import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("WindowCandidate")
struct WindowCandidateTests {
    private func window(
        _ id: CGWindowID, _ frame: CGRect, app: String = "App"
    ) -> WindowCandidate {
        WindowCandidate(windowID: id, ownerPID: 100, appName: app, frame: frame)
    }

    private let main = DisplayInfo(id: 1, frame: CGRect(x: 0, y: 0, width: 1470, height: 956))
    private let right = DisplayInfo(id: 2, frame: CGRect(x: 1470, y: 0, width: 1920, height: 1080))

    // MARK: - Hit

    @Test("the window under the mouse is the first one, front to back, that contains it")
    func hitTakesTheFrontMost() {
        let front = window(1, CGRect(x: 100, y: 100, width: 200, height: 200))
        let back = window(2, CGRect(x: 0, y: 0, width: 800, height: 600))

        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 150), in: [front, back]) == front)
        #expect(WindowCandidate.hit(at: CGPoint(x: 500, y: 500), in: [front, back]) == back)
        // The same two windows the other way round: now the big one is in front.
        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 150), in: [back, front]) == back)
    }

    @Test("a window that is covered completely can never be hit")
    func hitNeverReachesACoveredWindow() {
        let cover = window(1, CGRect(x: 0, y: 0, width: 800, height: 600))
        let covered = window(2, CGRect(x: 100, y: 100, width: 200, height: 200))

        for x in stride(from: 100.0, through: 299.0, by: 11) {
            for y in stride(from: 100.0, through: 299.0, by: 11) {
                #expect(
                    WindowCandidate.hit(at: CGPoint(x: x, y: y), in: [cover, covered]) == cover)
            }
        }
    }

    @Test("nothing is hit outside every window, or with no windows at all")
    func hitFindsNothing() {
        let one = window(1, CGRect(x: 100, y: 100, width: 200, height: 200))
        #expect(WindowCandidate.hit(at: CGPoint(x: 50, y: 50), in: [one]) == nil)
        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 150), in: []) == nil)
    }

    @Test("the left and top edges belong to the window, the right and bottom edges do not")
    func hitEdges() {
        // On screen the top edge is the larger y: the window covers 100...300 in both directions.
        let one = window(1, CGRect(x: 100, y: 100, width: 200, height: 200))

        #expect(WindowCandidate.hit(at: CGPoint(x: 100, y: 200), in: [one]) == one)
        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 300), in: [one]) == one)
        #expect(WindowCandidate.hit(at: CGPoint(x: 300, y: 200), in: [one]) == nil)
        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 100), in: [one]) == nil)
        #expect(WindowCandidate.hit(at: CGPoint(x: 99.9, y: 200), in: [one]) == nil)
        #expect(WindowCandidate.hit(at: CGPoint(x: 150, y: 300.1), in: [one]) == nil)
    }

    @Test("two windows that touch share no point: the edge belongs to the one below or right")
    func hitOnASharedEdge() {
        let upper = window(1, CGRect(x: 0, y: 500, width: 400, height: 400))
        let lower = window(2, CGRect(x: 0, y: 100, width: 400, height: 400))
        // y = 500 is the bottom edge of the upper window and the top edge of the lower one.
        #expect(WindowCandidate.hit(at: CGPoint(x: 10, y: 500), in: [upper, lower]) == lower)
    }

    // MARK: - Visible parts

    @Test("a window on one display has one part, the window itself")
    func partsOnOneDisplay() {
        let one = window(1, CGRect(x: 100, y: 100, width: 200, height: 200))
        #expect(one.visibleParts(on: [main, right]) == [1: one.frame])
    }

    @Test("a window across two displays has a part on each, clipped to the display")
    func partsAcrossTwoDisplays() {
        let across = window(1, CGRect(x: 1370, y: 100, width: 300, height: 200))

        let parts = across.visibleParts(on: [main, right])

        #expect(parts[1] == CGRect(x: 1370, y: 100, width: 100, height: 200))
        #expect(parts[2] == CGRect(x: 1470, y: 100, width: 200, height: 200))
        #expect(parts.count == 2)
    }

    @Test("the part of a window that sticks out of the screen is cut off")
    func partsOfAWindowThatSticksOut() {
        let out = window(1, CGRect(x: -100, y: 900, width: 400, height: 300))
        #expect(
            out.visibleParts(on: [main]) == [1: CGRect(x: 0, y: 900, width: 300, height: 56)])
    }

    @Test("a window that touches a display only along an edge has no part on it")
    func partsOfAWindowThatOnlyTouches() {
        let touching = window(1, CGRect(x: 1470, y: 100, width: 200, height: 200))
        #expect(touching.visibleParts(on: [main]).isEmpty)
        #expect(touching.visibleParts(on: [main, right]) == [2: touching.frame])
    }

    @Test("a window that is on no display has no parts")
    func partsOfAWindowThatIsOffScreen() {
        let away = window(1, CGRect(x: 5000, y: 5000, width: 200, height: 200))
        #expect(away.visibleParts(on: [main, right]).isEmpty)
    }
}
