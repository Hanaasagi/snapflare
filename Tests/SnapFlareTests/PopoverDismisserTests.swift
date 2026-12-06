import Testing

@testable import SnapFlare

/// Counts what a test closure was asked to do. A class, so that the closure can change it.
@MainActor
private final class Closings {
    var count = 0
}

@MainActor
@Suite("PopoverDismisser")
struct PopoverDismisserTests {
    @Test("asking before the popover has ever shown itself does nothing, and is not remembered")
    func beforeTheFirstShow() {
        let dismisser = PopoverDismisser()
        let closings = Closings()

        dismisser.dismiss()
        dismisser.register { closings.count += 1 }

        #expect(closings.count == 0)
    }

    @Test("dismissing runs what the popover registered, each time it is asked")
    func runsWhatWasRegistered() {
        let dismisser = PopoverDismisser()
        let closings = Closings()
        dismisser.register { closings.count += 1 }

        dismisser.dismiss()
        dismisser.dismiss()

        #expect(closings.count == 2)
    }

    @Test("a popover that registers again replaces the earlier one")
    func newestRegistrationCounts() {
        let dismisser = PopoverDismisser()
        let old = Closings()
        let new = Closings()
        dismisser.register { old.count += 1 }
        dismisser.register { new.count += 1 }

        dismisser.dismiss()

        #expect(old.count == 0)
        #expect(new.count == 1)
    }
}
