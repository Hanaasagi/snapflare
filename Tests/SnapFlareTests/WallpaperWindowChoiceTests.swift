import CoreGraphics
import Testing

@testable import SnapFlare

/// Which window of the screen holds the wallpaper (F-005, M10.3). The windows here are made up
/// the way the Window Server lists them; the real list is for the L4 steps.
@Suite("WallpaperWindowChoice")
struct WallpaperWindowChoiceTests {
    private let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let second = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
    /// A level below the icons of the desktop, which is where the wallpaper is, and the level of
    /// the icons.
    private let bottom = -2_147_483_624
    private let icons = -2_147_483_603

    private func window(
        id: CGWindowID = 1, owner: String? = "com.apple.dock", title: String? = "Wallpaper-1",
        frame: CGRect? = nil, layer: Int? = nil, onScreen: Bool = true
    ) -> WallpaperWindow {
        WallpaperWindow(
            id: id, ownerBundleID: owner, title: title, frame: frame ?? display,
            layer: layer ?? bottom, isOnScreen: onScreen)
    }

    private func choose(_ windows: [WallpaperWindow], on frame: CGRect? = nil) -> CGWindowID? {
        WallpaperWindowChoice.choose(from: windows, on: frame ?? display, highestLayer: icons)?.id
    }

    @Test("the window of the Dock called Wallpaper that is as large as the display is the one")
    func theWallpaperWindow() {
        #expect(choose([window(id: 7)]) == 7)
        #expect(WallpaperWindowChoice.ownerBundleID == "com.apple.dock")
        #expect(WallpaperWindowChoice.titlePrefix == "Wallpaper-")
    }

    @Test("the title after the prefix is whatever it is: it changes with every login")
    func theTitleChanges() {
        #expect(choose([window(id: 3, title: "Wallpaper-5C2F9A6B-0A1D")]) == 3)
        #expect(choose([window(id: 4, title: "Wallpaper-")]) == 4)
    }

    @Test("a window of another app is not the wallpaper, whatever it is called")
    func otherOwners() {
        #expect(choose([window(owner: "com.apple.WindowServer")]) == nil)
        #expect(choose([window(owner: "com.example.app")]) == nil)
        #expect(choose([window(owner: nil)]) == nil)
    }

    @Test("a window of the Dock with another name is not the wallpaper")
    func otherTitles() {
        #expect(choose([window(title: "Dock")]) == nil)
        #expect(choose([window(title: "wallpaper-1")]) == nil)
        #expect(choose([window(title: "Desktop Wallpaper-1")]) == nil)
        #expect(choose([window(title: nil)]) == nil)
        #expect(choose([window(title: "")]) == nil)
    }

    @Test("the wallpaper of a Space that is not on screen is not the one that is shown")
    func notOnScreen() {
        #expect(choose([window(id: 1, onScreen: false)]) == nil)
        #expect(choose([window(id: 1, onScreen: false), window(id: 2)]) == 2)
    }

    @Test("a window above the icons of the desktop is not the wallpaper")
    func tooHigh() {
        #expect(choose([window(layer: icons)]) == 1)
        #expect(choose([window(layer: icons + 1)]) == nil)
        #expect(choose([window(layer: 0)]) == nil)
        #expect(choose([window(layer: Int.min)]) == 1)
    }

    @Test("a window must be as large as the display, give or take two points at each edge")
    func frameTolerance() {
        #expect(WallpaperWindowChoice.tolerance == 2)
        let wide = display.insetBy(dx: -2, dy: -2)
        #expect(choose([window(frame: wide)]) == 1)
        #expect(choose([window(frame: display.insetBy(dx: 2, dy: 2))]) == 1)
        #expect(choose([window(frame: display.insetBy(dx: -3, dy: 0))]) == nil)
        #expect(choose([window(frame: display.insetBy(dx: 0, dy: 3))]) == nil)
        #expect(choose([window(frame: display.offsetBy(dx: 3, dy: 0))]) == nil)
        #expect(choose([window(frame: CGRect(x: 0, y: 0, width: 800, height: 600))]) == nil)
    }

    @Test("each display has its own wallpaper window, and the one of the display asked for is it")
    func severalDisplays() {
        let windows = [window(id: 1, frame: display), window(id: 2, frame: second)]
        #expect(choose(windows, on: display) == 1)
        #expect(choose(windows, on: second) == 2)
        #expect(choose(windows, on: CGRect(x: -1920, y: 0, width: 1920, height: 1080)) == nil)
    }

    @Test("of several that fit, the first is the one")
    func theFirst() {
        #expect(choose([window(id: 5), window(id: 6)]) == 5)
    }

    @Test("with no windows there is no wallpaper, and that is not a failure")
    func noWindows() {
        #expect(choose([]) == nil)
    }

    @Test("a frame is the display's when each edge is within the tolerance")
    func covers() {
        #expect(WallpaperWindowChoice.covers(display, with: display))
        #expect(WallpaperWindowChoice.covers(display, with: display.offsetBy(dx: 2, dy: -2)))
        #expect(!WallpaperWindowChoice.covers(display, with: display.offsetBy(dx: 2.5, dy: 0)))
    }
}
