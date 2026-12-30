import Testing

@testable import SnapFlare

/// What the setting asked of the world, in the order it happened.
@MainActor
private final class World {
    struct Count: Equatable {
        let days: Int
        let current: Int
    }

    struct Question: Equatable {
        let days: Int
        let count: Int
    }

    var saved: [Int] = []
    var counted: [Count] = []
    var asked: [Question] = []
    var applied = 0
    /// How many screenshots a shorter time deletes.
    var affected = 0
    /// What the user answers when asked.
    var answer = true

    // Clearing all of them.
    /// How many recent screenshots there are.
    var recentCount = 0
    /// What the user is asked when all of them are to be cleared: how many there are.
    var askedToClear: [Int] = []
    /// What the user answers to that.
    var clearAnswer = true
    /// How many times everything was deleted.
    var cleared = 0
    /// How many of the recent screenshots cannot be deleted, and are there after clearing.
    var staysAfterClearing = 0
}

@MainActor
@Suite("RecentsSettings")
struct RecentsSettingsTests {
    private let world = World()

    private func make(days: Int = 7) -> RecentsSettings {
        let world = world
        return RecentsSettings(
            days: days,
            save: { world.saved.append($0) },
            affected: { days, current in
                world.counted.append(.init(days: days, current: current))
                return world.affected
            },
            confirm: { days, count in
                world.asked.append(.init(days: days, count: count))
                return world.answer
            },
            applied: { world.applied += 1 },
            count: { world.recentCount },
            clearAll: {
                world.cleared += 1
                world.recentCount = world.staysAfterClearing
            },
            confirmClear: { count in
                world.askedToClear.append(count)
                return world.clearAnswer
            })
    }

    @Test("it starts with the days in effect, brought into the range")
    func starts() {
        #expect(make().days == 7)
        #expect(make(days: 30).days == 30)
        #expect(make(days: 0).days == 1)
        #expect(make(days: 1_000).days == 365)
    }

    // MARK: - What is offered

    @Test("it offers 1, 7, 30, 60 and 90 days, which are in the range and include the default")
    func presets() {
        #expect(RecentsSettings.presets == [1, 7, 30, 60, 90])
        #expect(RecentsSettings.presets.allSatisfy(RecentRetention.allowedDays.contains))
        #expect(RecentsSettings.presets.contains(RecentRetention.standardDays))
    }

    @Test("it offers those five, whichever of them is in effect")
    func offersThePresets() {
        for days in RecentsSettings.presets {
            #expect(make(days: days).choices == RecentsSettings.presets, "\(days) days")
        }
    }

    @Test("days that are none of the five, from an earlier build or an edit, are offered as well")
    func offersWhatIsInEffect() {
        #expect(make(days: 14).choices == [1, 7, 14, 30, 60, 90])
        #expect(make(days: 3).choices == [1, 3, 7, 30, 60, 90])
        #expect(make(days: 365).choices == [1, 7, 30, 60, 90, 365])
    }

    @Test("they are offered only while they are in effect: another choice takes them off")
    func unusualDaysGoWithTheChoice() async {
        let settings = make(days: 14)

        #expect(await settings.choose(30))

        #expect(settings.choices == RecentsSettings.presets)
    }

    // MARK: - Choosing

    @Test("more days are saved and applied without asking, and nothing is counted")
    func longerWithoutAsking() async {
        world.affected = 5
        let settings = make()

        #expect(await settings.choose(30))

        #expect(world.saved == [30])
        #expect(settings.days == 30)
        #expect(world.counted.isEmpty)
        #expect(world.asked.isEmpty)
        #expect(world.applied == 1)
    }

    @Test("fewer days that delete nothing are saved without asking")
    func shorterThatDeletesNothing() async {
        world.affected = 0
        let settings = make()

        #expect(await settings.choose(1))

        #expect(world.counted == [.init(days: 1, current: 7)])
        #expect(world.asked.isEmpty)
        #expect(world.saved == [1])
        #expect(settings.days == 1)
        #expect(world.applied == 1)
    }

    @Test("fewer days that delete screenshots ask first, and are saved when the user agrees")
    func shorterThatDeletesAsks() async {
        world.affected = 4
        let settings = make()

        #expect(await settings.choose(1))

        #expect(world.asked == [.init(days: 1, count: 4)])
        #expect(world.saved == [1])
        #expect(settings.days == 1)
        #expect(world.applied == 1)
    }

    @Test("declining leaves the days as they were, and says so, for the pop-up to show them again")
    func declining() async {
        world.affected = 4
        world.answer = false
        let settings = make()

        #expect(!(await settings.choose(1)))

        #expect(world.asked.count == 1)
        #expect(world.saved.isEmpty)
        #expect(settings.days == 7)
        #expect(world.applied == 0)
    }

    @Test("days that are none of the five stay in effect, and on offer, when a choice is declined")
    func decliningKeepsUnusualDays() async {
        world.affected = 2
        world.answer = false
        let settings = make(days: 14)

        #expect(!(await settings.choose(1)))

        #expect(settings.days == 14)
        #expect(settings.choices == [1, 7, 14, 30, 60, 90])
    }

    @Test("choosing the days that are in effect does nothing: nothing is counted, saved or applied")
    func theSameDays() async {
        let settings = make()

        #expect(await settings.choose(7))

        #expect(world.saved.isEmpty)
        #expect(world.counted.isEmpty)
        #expect(world.asked.isEmpty)
        #expect(world.applied == 0)
    }

    @Test("a number outside 1 to 365 is brought into it before it is asked about or saved")
    func outsideTheRange() async {
        let settings = make()

        #expect(await settings.choose(999))
        #expect(world.saved == [365])
        #expect(settings.days == 365)

        world.affected = 2
        #expect(await settings.choose(0))
        #expect(world.asked == [.init(days: 1, count: 2)])
        #expect(world.saved == [365, 1])
        #expect(settings.days == 1)
    }

    @Test("the days in effect are what the next choice is counted against")
    func countedAgainstTheDaysInEffect() async {
        let settings = make()
        #expect(await settings.choose(30))
        world.affected = 1

        #expect(await settings.choose(7))

        #expect(world.counted == [.init(days: 7, current: 30)])
        #expect(world.asked == [.init(days: 7, count: 1)])
    }

    @Test("after a declined choice the next one is asked about again")
    func askedAgainAfterDeclining() async {
        world.affected = 3
        world.answer = false
        let settings = make()
        #expect(!(await settings.choose(1)))

        world.answer = true
        #expect(await settings.choose(1))

        #expect(world.asked == [.init(days: 1, count: 3), .init(days: 1, count: 3)])
        #expect(world.saved == [1])
        #expect(settings.days == 1)
    }

    // MARK: - Clearing all of them

    @Test("it starts with the number of recent screenshots there are")
    func startsWithTheCount() {
        world.recentCount = 4

        #expect(make().recentCount == 4)
    }

    @Test("clearing asks how many are about to go, and deletes them all when the user agrees")
    func clearingAsksThenDeletes() async {
        world.recentCount = 4
        let settings = make()

        #expect(await settings.clear())

        #expect(world.askedToClear == [4])
        #expect(world.cleared == 1)
        #expect(settings.recentCount == 0)
    }

    @Test("declining deletes nothing and keeps the count")
    func decliningToClear() async {
        world.recentCount = 4
        world.clearAnswer = false
        let settings = make()

        #expect(!(await settings.clear()))

        #expect(world.askedToClear == [4])
        #expect(world.cleared == 0)
        #expect(settings.recentCount == 4)
    }

    @Test("with none to clear nothing is asked and nothing is deleted")
    func clearingNothing() async {
        let settings = make()

        #expect(!(await settings.clear()))

        #expect(world.askedToClear.isEmpty)
        #expect(world.cleared == 0)
    }

    @Test("a count that was out of date is read again when a click finds there are none")
    func staleCountIsReadAgain() async {
        world.recentCount = 4
        let settings = make()
        world.recentCount = 0

        #expect(!(await settings.clear()))

        #expect(settings.recentCount == 0)
        #expect(world.askedToClear.isEmpty)
    }

    @Test("a count that was out of date is not what is asked about: the number now is")
    func staleCountIsNotAsked() async {
        world.recentCount = 4
        let settings = make()
        world.recentCount = 6

        #expect(await settings.clear())

        #expect(world.askedToClear == [6])
    }

    @Test("looking again picks up screenshots that came or went since")
    func refreshingTheCount() {
        let settings = make()
        #expect(settings.recentCount == 0)

        world.recentCount = 3
        settings.refresh()
        #expect(settings.recentCount == 3)

        world.recentCount = 0
        settings.refresh()
        #expect(settings.recentCount == 0)
    }

    @Test("the button is off while the records go, and looking again finds the ones that stayed")
    func whatStaysIsFoundAgain() async {
        world.recentCount = 4
        world.staysAfterClearing = 2
        let settings = make()

        await settings.clear()
        #expect(settings.recentCount == 0)

        settings.refresh()
        #expect(settings.recentCount == 2)
    }

    @Test("clearing leaves the days alone: nothing is saved, counted or applied")
    func clearingLeavesTheDays() async {
        world.recentCount = 4
        let settings = make()

        await settings.clear()

        #expect(settings.days == 7)
        #expect(world.saved.isEmpty)
        #expect(world.counted.isEmpty)
        #expect(world.applied == 0)
    }
}
