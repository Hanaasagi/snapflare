import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// A window source that a test scripts: which windows `window(number:)` finds, which one
/// `mainWindow()` finds, and whether System Settings is running. It counts what it was asked.
final class FakeSettingsWindows: SettingsWindowSource {
    var running = true
    var byNumber: [Int: SettingsWindow] = [:]
    var main: SettingsWindow?

    private(set) var listings = 0
    private(set) var lookups = 0
    private(set) var runningAsked = 0

    func isRunning() -> Bool {
        runningAsked += 1
        return running
    }

    func window(number: Int) -> SettingsWindow? {
        lookups += 1
        return byNumber[number]
    }

    func mainWindow() -> SettingsWindow? {
        listings += 1
        return main
    }

    /// The window is on screen: the list has it and so has the lookup by its number.
    func show(_ window: SettingsWindow) {
        main = window
        byNumber[window.number] = window
    }

    /// The window is gone from both.
    func hideEverything() {
        main = nil
        byNumber = [:]
    }
}

extension SettingsWindow {
    /// A window of the size System Settings opens with.
    static func sample(number: Int = 7, x: CGFloat = 196, y: CGFloat = 302) -> SettingsWindow {
        SettingsWindow(
            number: number, frame: CGRect(x: x, y: y, width: 723, height: 575), layer: 0,
            alpha: 1, isOnScreen: true)
    }
}

@Suite("PermissionGuideTracker")
struct PermissionGuideTrackerTests {
    private func tracker(startedAt: TimeInterval = 100) -> PermissionGuideTracker {
        PermissionGuideTracker(startedAt: startedAt)
    }

    // MARK: Finding the window

    @Test("with no window the card waits, and after five seconds the guide gives up")
    func noWindow() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        #expect(tracker.tick(now: 100, source: source) == .searching)
        #expect(tracker.tick(now: 102, source: source) == .searching)
        #expect(tracker.tick(now: 104.9, source: source) == .searching)
        #expect(tracker.tick(now: 105, source: source) == .close(.noWindowFound))
    }

    @Test("a window that turns up in time is followed")
    func windowTurnsUp() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        #expect(tracker.tick(now: 100, source: source) == .searching)
        source.show(.sample())
        #expect(tracker.tick(now: 101, source: source) == .follow(.sample()))
    }

    @Test("a window that comes at 4.9 seconds is still followed")
    func windowJustInTime() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        _ = tracker.tick(now: 100, source: source)
        source.show(.sample())
        #expect(tracker.tick(now: 104.9, source: source) == .follow(.sample()))
    }

    @Test("the windows are listed at most ten times a second while there is none")
    func listingIsThrottled() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        var now: TimeInterval = 100
        for _ in 0..<60 {  // one second of frames at 60 Hz
            _ = tracker.tick(now: now, source: source)
            now += 1.0 / 60
        }
        #expect(source.listings >= 9 && source.listings <= 11)
    }

    // MARK: Following

    @Test("a window that was found is looked up by its number, and the list is not read again")
    func lookupByNumber() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        #expect(source.listings == 1)
        var now: TimeInterval = 100
        for _ in 0..<30 {
            now += 1.0 / 60
            #expect(tracker.tick(now: now, source: source) == .follow(.sample()))
        }
        #expect(source.listings == 1)
        #expect(source.lookups == 30)
    }

    @Test("the position of the window is the one of the lookup")
    func followsMoves() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        let moved = SettingsWindow.sample(x: 300, y: 350)
        source.byNumber[7] = moved
        #expect(tracker.tick(now: 100.02, source: source) == .follow(moved))
    }

    @Test("when the window is gone the list is read, and another window is followed")
    func anotherWindow() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample(number: 7))
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        let other = SettingsWindow.sample(number: 9)
        source.show(other)
        #expect(tracker.tick(now: 101, source: source) == .follow(other))
        // And from here on the new one is looked up by its number.
        let listings = source.listings
        _ = tracker.tick(now: 101.02, source: source)
        #expect(source.listings == listings)
    }

    // MARK: Missing for a moment

    @Test("a window that is missing for less than half a second does not take the card away")
    func missingForAMoment() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        #expect(tracker.tick(now: 101, source: source) == .holding)
        #expect(tracker.tick(now: 101.3, source: source) == .holding)
        #expect(tracker.tick(now: 101.49, source: source) == .holding)
    }

    @Test("a window that has been missing for half a second hides the card")
    func missingForHalfASecond() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        #expect(tracker.tick(now: 101, source: source) == .holding)
        #expect(tracker.tick(now: 101.5, source: source) == .hide)
        #expect(tracker.tick(now: 105, source: source) == .hide)
    }

    @Test("the card is back the moment the window is, with nothing in between")
    func comesBack() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        #expect(tracker.tick(now: 101, source: source) == .holding)
        #expect(tracker.tick(now: 102, source: source) == .hide)
        source.show(.sample())
        #expect(tracker.tick(now: 102.2, source: source) == .follow(.sample()))
    }

    @Test("a window that came back starts the half second again when it goes")
    func timerStartsAgain() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        #expect(tracker.tick(now: 101, source: source) == .holding)
        source.show(.sample())
        #expect(tracker.tick(now: 101.3, source: source) == .follow(.sample()))
        source.hideEverything()
        #expect(tracker.tick(now: 101.4, source: source) == .holding)
        #expect(tracker.tick(now: 101.8, source: source) == .holding)
        #expect(tracker.tick(now: 101.9, source: source) == .hide)
    }

    @Test("a window that was seen once is never a missing window for the five seconds")
    func foundOnceIsNotNoWindow() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        _ = tracker.tick(now: 100, source: source)
        source.show(.sample())
        _ = tracker.tick(now: 103, source: source)
        source.hideEverything()
        #expect(tracker.tick(now: 104, source: source) == .holding)
        #expect(tracker.tick(now: 110, source: source) == .hide)
    }

    // MARK: Ending

    @Test("when System Settings quits, the guide ends")
    func settingsQuit() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        source.running = false
        #expect(tracker.tick(now: 101, source: source) == .close(.systemSettingsQuit))
    }

    @Test("a System Settings that runs without a window does not end the guide")
    func runningWithoutWindow() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        for now in stride(from: 101.0, through: 130.0, by: 1.0) {
            let output = tracker.tick(now: now, source: source)
            #expect(output == .holding || output == .hide)
        }
    }

    @Test("a System Settings that quits is noticed within half a second")
    func quitIsNoticedQuickly() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        // The window is missing and System Settings runs: that is what the answer is.
        #expect(tracker.tick(now: 101, source: source) == .holding)
        source.running = false
        // Not asked again at once.
        #expect(tracker.tick(now: 101.4, source: source) == .holding)
        // Half a second after the last time, it is.
        #expect(tracker.tick(now: 101.5, source: source) == .close(.systemSettingsQuit))
    }

    @Test("a window that is gone is not looked up by its number again")
    func goneWindowIsNotLookedUpAgain() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        _ = tracker.tick(now: 100.02, source: source)
        #expect(source.lookups == 1)
        // The list is not read for a tenth of a second, and the number is no use any more.
        _ = tracker.tick(now: 100.04, source: source)
        _ = tracker.tick(now: 100.06, source: source)
        #expect(source.lookups == 1)
        #expect(source.listings == 1)
    }

    @Test("whether System Settings runs is asked at most twice a second")
    func runningIsThrottled() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        _ = tracker.tick(now: 100, source: source)
        source.hideEverything()
        var now: TimeInterval = 101
        for _ in 0..<60 {
            _ = tracker.tick(now: now, source: source)
            now += 1.0 / 60
        }
        // Once at the start, and once half a second later: sixty ticks are a second.
        #expect(source.runningAsked == 2)
    }

    @Test("a guide ends after fifteen minutes, with a window or without")
    func timeUp() {
        var tracker = tracker()
        let source = FakeSettingsWindows()
        source.show(.sample())
        #expect(tracker.tick(now: 100, source: source) == .follow(.sample()))
        #expect(tracker.tick(now: 100 + 899.9, source: source) == .follow(.sample()))
        #expect(tracker.tick(now: 100 + 900, source: source) == .close(.timedOut))
    }

    // MARK: Which window

    private func window(
        number: Int, width: CGFloat = 723, height: CGFloat = 575, layer: Int = 0,
        alpha: Double = 1, onScreen: Bool = true
    ) -> SettingsWindow {
        SettingsWindow(
            number: number, frame: CGRect(x: 0, y: 0, width: width, height: height), layer: layer,
            alpha: alpha, isOnScreen: onScreen)
    }

    @Test("the window to follow is the largest ordinary one that can be seen")
    func mainWindow() {
        let windows = [
            window(number: 1, width: 400, height: 300),
            window(number: 2),
            window(number: 3, width: 700, height: 500),
        ]
        #expect(SettingsWindow.main(in: windows)?.number == 2)
    }

    @Test("small windows, other layers, see-through windows and those off screen are not followed")
    func notTheMainWindow() {
        #expect(SettingsWindow.main(in: []) == nil)
        #expect(SettingsWindow.main(in: [window(number: 1, width: 320, height: 240)]) == nil)
        #expect(SettingsWindow.main(in: [window(number: 1, width: 321, height: 240)]) == nil)
        #expect(SettingsWindow.main(in: [window(number: 1, width: 321, height: 241)])?.number == 1)
        #expect(SettingsWindow.main(in: [window(number: 1, layer: 25)]) == nil)
        #expect(SettingsWindow.main(in: [window(number: 1, alpha: 0)]) == nil)
        #expect(SettingsWindow.main(in: [window(number: 1, onScreen: false)]) == nil)
    }

    @Test("the large window is chosen over a larger one that cannot be seen")
    func largestVisible() {
        let windows = [
            window(number: 1, width: 1000, height: 900, onScreen: false),
            window(number: 2),
        ]
        #expect(SettingsWindow.main(in: windows)?.number == 2)
    }
}
