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
    /// Runs in the middle of the question, as the focus leaving the field does.
    var whileAsking: () -> Void = {}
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
                world.whileAsking()
                return world.answer
            },
            applied: { world.applied += 1 })
    }

    @Test("it starts with the days in effect, brought into the range")
    func starts() {
        #expect(make().days == 7)
        #expect(make().draft == "7")
        #expect(make(days: 0).days == 1)
        #expect(make(days: 1_000).draft == "365")
    }

    @Test("typing keeps the digits, the full-width ones too, and drops everything else")
    func typingKeepsDigits() {
        let settings = make()
        let cases = [
            ("3a0 d", "30"), ("", ""), ("３６５", "365"), ("١٢", "12"), ("²五½", ""), ("-5", "5"),
            ("1.5", "15"),
        ]

        for (typed, expected) in cases {
            settings.type(typed)
            #expect(settings.draft == expected, "typed \(typed)")
        }
    }

    @Test("typing stops at nine digits, so that whatever is pasted fits in a number")
    func typingStopsAtNineDigits() {
        let settings = make()

        settings.type("1234567890123")

        #expect(settings.draft == "123456789")
        settings.commit()
        #expect(world.saved == [365])
    }

    @Test("typing only changes the draft: nothing is counted, asked or saved")
    func typingOnlyDrafts() {
        let settings = make()

        settings.type("3")
        settings.type("30")

        #expect(settings.draft == "30")
        #expect(settings.days == 7)
        #expect(world.saved.isEmpty)
        #expect(world.counted.isEmpty)
        #expect(world.asked.isEmpty)
        #expect(world.applied == 0)
    }

    @Test("more days are saved and applied without asking, and nothing is counted")
    func longerWithoutAsking() {
        world.affected = 5
        let settings = make()

        settings.type("30")
        settings.commit()

        #expect(world.saved == [30])
        #expect(settings.days == 30)
        #expect(settings.draft == "30")
        #expect(world.counted.isEmpty)
        #expect(world.asked.isEmpty)
        #expect(world.applied == 1)
    }

    @Test("fewer days that delete nothing are saved without asking")
    func shorterThatDeletesNothing() {
        world.affected = 0
        let settings = make()

        settings.type("3")
        settings.commit()

        #expect(world.counted == [.init(days: 3, current: 7)])
        #expect(world.asked.isEmpty)
        #expect(world.saved == [3])
        #expect(settings.days == 3)
        #expect(world.applied == 1)
    }

    @Test("fewer days that delete screenshots ask first, and are saved when the user agrees")
    func shorterThatDeletesAsks() {
        world.affected = 4
        let settings = make()

        settings.type("3")
        settings.commit()

        #expect(world.asked == [.init(days: 3, count: 4)])
        #expect(world.saved == [3])
        #expect(settings.days == 3)
        #expect(settings.draft == "3")
        #expect(world.applied == 1)
    }

    @Test("declining leaves the days as they were and puts them back in the field")
    func declining() {
        world.affected = 4
        world.answer = false
        let settings = make()

        settings.type("3")
        settings.commit()

        #expect(world.asked.count == 1)
        #expect(world.saved.isEmpty)
        #expect(settings.days == 7)
        #expect(settings.draft == "7")
        #expect(world.applied == 0)
    }

    @Test("a number outside 1 to 365 is brought into it before it is asked about or saved")
    func outsideTheRange() {
        let settings = make()

        settings.type("999")
        settings.commit()
        #expect(world.saved == [365])
        #expect(settings.draft == "365")

        world.affected = 2
        settings.type("0")
        settings.commit()
        #expect(world.asked == [.init(days: 1, count: 2)])
        #expect(world.saved == [365, 1])
        #expect(settings.days == 1)
        #expect(settings.draft == "1")
    }

    @Test("a draft that is not a number goes back to the days in effect, and asks nothing")
    func notANumber() {
        let settings = make()

        settings.type("abc")
        #expect(settings.draft.isEmpty)
        settings.commit()

        #expect(settings.draft == "7")
        #expect(world.saved.isEmpty)
        #expect(world.asked.isEmpty)
        #expect(world.applied == 0)
    }

    @Test("the same number is not saved again, and leading zeros are tidied away")
    func theSameNumber() {
        let settings = make()

        settings.type("007")
        settings.commit()

        #expect(settings.draft == "7")
        #expect(world.saved.isEmpty)
        #expect(world.counted.isEmpty)
        #expect(world.applied == 0)
    }

    @Test("Escape puts back the days in effect")
    func revert() {
        let settings = make()
        settings.type("12")

        settings.revert()

        #expect(settings.draft == "7")
        #expect(settings.days == 7)
        #expect(world.saved.isEmpty)
    }

    @Test("a commit that arrives while the question is open does not ask again")
    func noSecondQuestion() {
        world.affected = 4
        let settings = make()
        // The focus leaves the field while the question is open, once. Were it to ask again,
        // the second question would be answered the same way, and the test would see two.
        var arrived = 0
        world.whileAsking = {
            guard arrived == 0 else { return }
            arrived += 1
            settings.commit()
        }

        settings.type("3")
        settings.commit()

        #expect(world.asked.count == 1)
        #expect(world.saved == [3])
        #expect(world.applied == 1)
    }

    @Test("the days in effect are what the next change is counted against")
    func countedAgainstTheDaysInEffect() {
        let settings = make()
        settings.type("30")
        settings.commit()
        world.affected = 1

        settings.type("10")
        settings.commit()

        #expect(world.counted == [.init(days: 10, current: 30)])
        #expect(world.asked == [.init(days: 10, count: 1)])
    }
}
