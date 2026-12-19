import AppKit
import CoreGraphics
import Testing

@testable import SnapFlare

@Suite("SettingsWindowList")
@MainActor
struct SettingsWindowListTests {
    /// An entry as `CGWindowListCopyWindowInfo` gives it.
    private func info(
        number: Int = 42, pid: Int32 = 321,
        bounds: CGRect? = CGRect(x: 196, y: 302, width: 723, height: 575),
        layer: Int? = 0, alpha: Double? = 1, onScreen: Bool? = true
    ) -> [String: Any] {
        var info: [String: Any] = [
            kCGWindowNumber as String: number, kCGWindowOwnerPID as String: pid,
        ]
        if let bounds { info[kCGWindowBounds as String] = bounds.dictionaryRepresentation }
        if let layer { info[kCGWindowLayer as String] = layer }
        if let alpha { info[kCGWindowAlpha as String] = alpha }
        if let onScreen { info[kCGWindowIsOnscreen as String] = onScreen }
        return info
    }

    @Test(
        "an entry of the window list is read for its number, owner, frame, layer, alpha and state")
    func parses() throws {
        let parsed = try #require(SettingsWindowList.parse(info()))
        #expect(parsed.ownerPID == 321)
        #expect(parsed.window.number == 42)
        #expect(parsed.window.frame == CGRect(x: 196, y: 302, width: 723, height: 575))
        #expect(parsed.window.layer == 0)
        #expect(parsed.window.alpha == 1)
        #expect(parsed.window.isOnScreen)
    }

    @Test("an entry without a frame, a number or an owner is no window")
    func missingParts() {
        #expect(SettingsWindowList.parse(info(bounds: nil)) == nil)
        var withoutNumber = info()
        withoutNumber[kCGWindowNumber as String] = nil
        #expect(SettingsWindowList.parse(withoutNumber) == nil)
        var withoutOwner = info()
        withoutOwner[kCGWindowOwnerPID as String] = nil
        #expect(SettingsWindowList.parse(withoutOwner) == nil)
    }

    @Test(
        "a window that does not say it is on screen is not on screen, and a missing alpha is opaque"
    )
    func defaults() throws {
        let parsed = try #require(
            SettingsWindowList.parse(info(layer: nil, alpha: nil, onScreen: nil)))
        #expect(!parsed.window.isOnScreen)
        #expect(parsed.window.alpha == 1)
        #expect(parsed.window.layer == 0)
    }

    @Test("a window of another layer is read as it is")
    func layer() throws {
        let parsed = try #require(SettingsWindowList.parse(info(layer: 25)))
        #expect(parsed.window.layer == 25)
    }

    @Test("the real window server says there is no window for a number nobody has")
    func unknownNumber() {
        let list = SettingsWindowList()
        #expect(list.window(number: 999_999_999) == nil)
        #expect(!SettingsWindowList.isWindow(999_999_998, above: 999_999_999))
    }

    /// The card follows the window on every frame of the display, 60 to 120 times a second, so a
    /// look at the window has to cost a small part of a frame (8 to 17 ms). When this was written
    /// the lookup by number took 0.1 ms and reading the whole list half a millisecond; the
    /// budgets are twenty times that, so that a slow machine does not fail them and a lookup that
    /// has become a real cost does.
    @Test("a look at the window costs a small part of a frame")
    func costsLittle() {
        let list = SettingsWindowList()
        let byNumber = Self.milliseconds { _ = list.window(number: 999_999_999) }
        #expect(byNumber < 2, "a lookup by number took \(byNumber) ms")
        let whole = Self.milliseconds { _ = list.mainWindow() }
        #expect(whole < 10, "reading the list took \(whole) ms")
    }

    /// What one call of `call` takes, in milliseconds, in the quietest of three batches of a
    /// hundred: other tests that run at the same time slow down a batch, hardly ever all three.
    private static func milliseconds(of call: () -> Void) -> Double {
        let rounds = 100
        var best = Double.infinity
        for _ in 0..<3 {
            let start = CFAbsoluteTimeGetCurrent()
            for _ in 0..<rounds { call() }
            best = min(best, (CFAbsoluteTimeGetCurrent() - start) * 1000 / Double(rounds))
        }
        return best
    }
}
