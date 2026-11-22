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

    private func candidates(_ infos: [[String: Any]], ownPID: Int32 = 999) -> [WindowCandidate] {
        WindowList.candidates(from: infos, primaryHeight: primaryHeight, ownPID: ownPID)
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
