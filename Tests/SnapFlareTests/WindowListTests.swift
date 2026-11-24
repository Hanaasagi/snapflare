import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("WindowList")
struct WindowListTests {
    private let primaryHeight: CGFloat = 956

    /// One entry of `CGWindowListCopyWindowInfo`, as the system writes it: the bounds are in
    /// screen coordinates with the origin at the top left of the primary display.
    private func info(
        id: Int = 1, pid: Int = 100, name: String? = "Finder", layer: Int = 0, alpha: Double = 1,
        bounds: CGRect? = CGRect(x: 100, y: 50, width: 400, height: 300)
    ) -> [String: Any] {
        var info: [String: Any] = [
            kCGWindowNumber as String: id,
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer,
            kCGWindowAlpha as String: alpha,
        ]
        if let name { info[kCGWindowOwnerName as String] = name }
        if let bounds { info[kCGWindowBounds as String] = bounds.dictionaryRepresentation }
        return info
    }

    private func candidates(
        _ infos: [[String: Any]], ownPID: Int32 = 999, keeping: Set<CGWindowID> = []
    ) -> [WindowCandidate] {
        WindowList.candidates(
            from: infos, primaryHeight: primaryHeight, ownPID: ownPID, keeping: keeping)
    }

    @Test("an ordinary window is a candidate, with its owner, id and a frame in AppKit coordinates")
    func ordinaryWindow() {
        let list = candidates([info(id: 7, pid: 123, name: "Finder")])

        #expect(
            list == [
                WindowCandidate(
                    windowID: 7, ownerPID: 123, appName: "Finder",
                    frame: CGRect(x: 100, y: 956 - 50 - 300, width: 400, height: 300))
            ])
    }

    @Test("the order of the system, front to back, is kept")
    func orderIsKept() {
        let list = candidates([info(id: 3), info(id: 1), info(id: 2)])
        #expect(list.map(\.windowID) == [3, 1, 2])
    }

    @Test("windows above or below the ordinary layer are left out: menu bar, Dock, desktop")
    func layerFilter() {
        let list = candidates([
            info(id: 1, layer: 0), info(id: 2, layer: 24), info(id: 3, layer: 25),
            info(id: 4, layer: 20), info(id: 5, layer: -2_147_483_623),
        ])
        #expect(list.map(\.windowID) == [1])
    }

    @Test("the windows of this app are left out")
    func ownWindows() {
        let list = candidates([info(id: 1, pid: 999), info(id: 2, pid: 100)], ownPID: 999)
        #expect(list.map(\.windowID) == [2])
    }

    /// The editor is a window of this app that the user may want a picture of (F-005).
    @Test("a window of this app that is asked for stays, and keeps its place in the order")
    func keptOwnWindows() {
        let list = candidates(
            [info(id: 1, pid: 999), info(id: 2, pid: 100), info(id: 3, pid: 999)],
            ownPID: 999, keeping: [3])
        #expect(list.map(\.windowID) == [2, 3])
    }

    @Test("asking for a window of this app does not bring back the others, nor a hidden one")
    func keptOwnWindowsAreStillFiltered() {
        let list = candidates(
            [
                info(id: 1, pid: 999), info(id: 2, pid: 999, alpha: 0),
                info(id: 3, pid: 999, layer: 25),
                info(id: 4, pid: 999, bounds: CGRect(x: 0, y: 0, width: 39, height: 100)),
            ],
            ownPID: 999, keeping: [2, 3, 4])
        #expect(list.isEmpty)
    }

    @Test("a window that is asked for but belongs to another app is just a candidate")
    func keptWindowsOfOthers() {
        let list = candidates([info(id: 1, pid: 100)], ownPID: 999, keeping: [1])
        #expect(list.map(\.windowID) == [1])
    }

    @Test("a window that cannot be seen is left out, a faint one is not")
    func alphaFilter() {
        let list = candidates([info(id: 1, alpha: 0), info(id: 2, alpha: 0.01)])
        #expect(list.map(\.windowID) == [2])
    }

    @Test("a window smaller than 40 points on a side is left out, 40 is enough")
    func sizeFilter() {
        let list = candidates([
            info(id: 1, bounds: CGRect(x: 0, y: 0, width: 39, height: 100)),
            info(id: 2, bounds: CGRect(x: 0, y: 0, width: 100, height: 39)),
            info(id: 3, bounds: CGRect(x: 0, y: 0, width: 40, height: 40)),
            info(id: 4, bounds: CGRect(x: 0, y: 0, width: 0, height: 0)),
        ])
        #expect(list.map(\.windowID) == [3])
    }

    @Test("an entry with a missing field is skipped, and the rest are kept")
    func missingFields() {
        var withoutNumber = info(id: 1)
        withoutNumber[kCGWindowNumber as String] = nil
        var withoutPID = info(id: 2)
        withoutPID[kCGWindowOwnerPID as String] = nil
        var withoutLayer = info(id: 3)
        withoutLayer[kCGWindowLayer as String] = nil
        var withoutAlpha = info(id: 4)
        withoutAlpha[kCGWindowAlpha as String] = nil

        let list = candidates([
            withoutNumber, withoutPID, withoutLayer, withoutAlpha, info(id: 5, name: nil),
            info(id: 6, bounds: nil), info(id: 7),
        ])

        #expect(list.map(\.windowID) == [7])
    }

    @Test("bounds that are not a rectangle make the entry be skipped")
    func damagedBounds() {
        var damaged = info(id: 1)
        damaged[kCGWindowBounds as String] = "not a rectangle"
        #expect(candidates([damaged, info(id: 2)]).map(\.windowID) == [2])
    }

    // MARK: - Title strips

    /// What a native full-screen window with a toolbar looks like in the list of the system, as
    /// measured on a Mac with a notch (macOS 26.6, a 1470 × 956 display): the title and the
    /// toolbar are a window of their own, in front of the window, as wide as it, and 16 points of
    /// it lie over the window's top edge. These are screen bounds, with the origin at the top.
    private let titleStrip = CGRect(x: 0, y: 33, width: 1470, height: 68)
    private let fullScreenWindow = CGRect(x: 0, y: 85, width: 1470, height: 871)

    @Test("the title strip of a full-screen window and the window are one candidate")
    func titleStripJoinsItsWindow() {
        let list = candidates([
            info(id: 20, pid: 100, bounds: titleStrip),
            info(id: 10, pid: 100, bounds: fullScreenWindow),
        ])

        // The window's own number is the one that stays; the frame holds both, which is the
        // strip at the top of the window (AppKit's y axis points up).
        #expect(
            list == [
                WindowCandidate(
                    windowID: 10, ownerPID: 100, appName: "Finder",
                    frame: CGRect(x: 0, y: 0, width: 1470, height: 923), companionIDs: [20])
            ])
        #expect(list.first?.isJoined == true)
    }

    @Test("a window that was not joined has no companions")
    func ordinaryWindowIsNotJoined() {
        #expect(candidates([info(id: 1)]).first?.isJoined == false)
    }

    @Test("a point on the strip and a point on the window both find the joined candidate")
    func joinedCandidateIsFoundOnBothParts() throws {
        let list = candidates([
            info(id: 20, pid: 100, bounds: titleStrip),
            info(id: 10, pid: 100, bounds: fullScreenWindow),
        ])

        // 40 and 600 points below the top of the screen.
        let onStrip = WindowCandidate.hit(at: CGPoint(x: 700, y: 956 - 40), in: list)
        let onWindow = WindowCandidate.hit(at: CGPoint(x: 700, y: 956 - 600), in: list)
        #expect(onStrip?.windowID == 10)
        #expect(onWindow?.windowID == 10)
    }

    @Test("a window of another app in the same place is not joined")
    func otherAppIsNotJoined() {
        let list = candidates([
            info(id: 20, pid: 200, bounds: titleStrip),
            info(id: 10, pid: 100, bounds: fullScreenWindow),
        ])
        #expect(list.map(\.windowID) == [20, 10])
        #expect(list.allSatisfy { !$0.isJoined })
    }

    @Test("a window that is not as wide, such as a sheet, is not joined")
    func narrowerWindowIsNotJoined() {
        let sheet = CGRect(x: 400, y: 33, width: 670, height: 120)
        let list = candidates([
            info(id: 20, pid: 100, bounds: sheet), info(id: 10, pid: 100, bounds: fullScreenWindow),
        ])
        #expect(list.map(\.windowID) == [20, 10])
    }

    @Test("two windows of an app that only touch, such as tiled halves, are not joined")
    func touchingWindowsAreNotJoined() {
        let top = CGRect(x: 0, y: 33, width: 1470, height: 450)
        let bottom = CGRect(x: 0, y: 483, width: 1470, height: 473)
        #expect(
            candidates([info(id: 1, pid: 100, bounds: top), info(id: 2, pid: 100, bounds: bottom)])
                .map(\.windowID) == [1, 2])
        #expect(
            candidates([info(id: 2, pid: 100, bounds: bottom), info(id: 1, pid: 100, bounds: top)])
                .map(\.windowID) == [2, 1])
    }

    @Test("a window behind the other one is not its title strip")
    func stripBehindTheWindowIsNotJoined() {
        let list = candidates([
            info(id: 10, pid: 100, bounds: fullScreenWindow),
            info(id: 20, pid: 100, bounds: titleStrip),
        ])
        #expect(list.map(\.windowID) == [10, 20])
        #expect(list.allSatisfy { !$0.isJoined })
    }

    @Test("a window that is as tall as the other one is not its title strip")
    func tallWindowIsNotJoined() {
        // In front, above and over the top of the window, but half as tall as it or more.
        let front = CGRect(x: 0, y: 33, width: 1470, height: 450)
        let back = CGRect(x: 0, y: 85, width: 1470, height: 871)
        let list = candidates([
            info(id: 1, pid: 100, bounds: front), info(id: 2, pid: 100, bounds: back),
        ])
        #expect(list.map(\.windowID) == [1, 2])
    }

    @Test("a joined candidate takes the place of the strip, and the windows between stay between")
    func joinedCandidateKeepsTheOrder() {
        let list = candidates([
            info(id: 1, pid: 300, bounds: CGRect(x: 600, y: 300, width: 300, height: 200)),
            info(id: 20, pid: 100, bounds: titleStrip),
            info(id: 2, pid: 400, bounds: CGRect(x: 100, y: 200, width: 500, height: 400)),
            info(id: 10, pid: 100, bounds: fullScreenWindow),
            info(id: 3, pid: 500, bounds: CGRect(x: 0, y: 0, width: 200, height: 200)),
        ])
        #expect(list.map(\.windowID) == [1, 10, 2, 3])
        #expect(list.map(\.companionIDs) == [[], [20], [], []])
    }

    @Test("each strip joins the window behind it that it fits, and every window joins once")
    func twoFullScreenWindowsOfOneApp() {
        // Two displays, each with a full-screen window of the app: the second one is to the right.
        let strip2 = titleStrip.offsetBy(dx: 1470, dy: 0)
        let window2 = fullScreenWindow.offsetBy(dx: 1470, dy: 0)
        let list = candidates([
            info(id: 20, pid: 100, bounds: titleStrip),
            info(id: 10, pid: 100, bounds: fullScreenWindow),
            info(id: 21, pid: 100, bounds: strip2), info(id: 11, pid: 100, bounds: window2),
        ])
        #expect(list.map(\.windowID) == [10, 11])
        #expect(list.map(\.companionIDs) == [[20], [21]])
    }

    // MARK: - Coordinates

    @Test("a frame is flipped between the top-left and the bottom-left origin")
    func flip() {
        let screen = CGRect(x: 100, y: 50, width: 400, height: 300)
        #expect(
            WindowList.flipped(screen, primaryHeight: 956)
                == CGRect(x: 100, y: 606, width: 400, height: 300))
    }

    @Test("flipping twice gives back the original frame")
    func flipIsItsOwnInverse() {
        let frames = [
            CGRect(x: 100, y: 50, width: 400, height: 300),
            CGRect(x: -1920, y: 20, width: 1920, height: 1080),
            CGRect(x: 0, y: -1080, width: 1920, height: 1080),
            CGRect(x: 1470, y: 956, width: 640, height: 480),
        ]
        for frame in frames {
            let there = WindowList.flipped(frame, primaryHeight: 956)
            #expect(WindowList.flipped(there, primaryHeight: 956) == frame)
        }
    }

    @Test("a window on a display left of the main one keeps its negative x")
    func displayLeftOfTheMainOne() {
        let list = candidates([info(bounds: CGRect(x: -1920, y: 0, width: 1920, height: 1080))])
        #expect(list.map(\.frame) == [CGRect(x: -1920, y: 956 - 1080, width: 1920, height: 1080)])
    }

    @Test("a window on a display above the main one is above it in AppKit coordinates too")
    func displayAboveTheMainOne() {
        // The system puts it at a negative y; AppKit puts it above the main display, which is
        // where y is larger than the height of the main display.
        let list = candidates([info(bounds: CGRect(x: 0, y: -1080, width: 1920, height: 1080))])
        #expect(list.map(\.frame) == [CGRect(x: 0, y: 956, width: 1920, height: 1080)])
    }

    @Test("a window on a display right of or below the main one")
    func displayRightOrBelow() {
        let list = candidates([
            info(id: 1, bounds: CGRect(x: 1470, y: 0, width: 1920, height: 1080)),
            info(id: 2, bounds: CGRect(x: 0, y: 956, width: 1920, height: 1080)),
        ])
        #expect(
            list.map(\.frame) == [
                CGRect(x: 1470, y: 956 - 1080, width: 1920, height: 1080),
                CGRect(x: 0, y: -1080, width: 1920, height: 1080),
            ])
    }
}
