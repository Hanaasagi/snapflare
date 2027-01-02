import Testing

@testable import SnapFlare

/// The warm/cold wait of the hover tooltip group (M12.5): the first hover of a spell waits the full
/// delay, a neighbouring control while a tip was just up waits only the short delay, and after the
/// grace window the next hover is a first one again. Pure, so no window or clock is needed; the real
/// timing and fade are for L4.
@MainActor
@Suite("ToolTipWindow")
struct ToolTipWindowTests {
    @Test("no tip yet: the first hover waits the full delay")
    func cold() {
        #expect(ToolTipWindow.delay(sinceLastActive: nil) == ToolTipWindow.firstDelay)
    }

    @Test("a tip just up: the next control waits only the short delay")
    func warm() {
        #expect(ToolTipWindow.delay(sinceLastActive: 0) == ToolTipWindow.adjacentDelay)
        #expect(ToolTipWindow.delay(sinceLastActive: 0.49) == ToolTipWindow.adjacentDelay)
    }

    @Test("after the grace window: a first hover again")
    func cooled() {
        #expect(
            ToolTipWindow.delay(sinceLastActive: ToolTipWindow.grace) == ToolTipWindow.firstDelay)
        #expect(ToolTipWindow.delay(sinceLastActive: 0.6) == ToolTipWindow.firstDelay)
    }

    @Test("the timings are the agreed ones")
    func constants() {
        #expect(ToolTipWindow.firstDelay == 0.6)
        #expect(ToolTipWindow.adjacentDelay == 0.1)
        #expect(ToolTipWindow.grace == 0.5)
        #expect(ToolTipWindow.fadeIn == 0.12)
        #expect(ToolTipWindow.fadeOut == 0.08)
    }
}
