import Testing

@testable import SnapFlare

/// What the reasons to cover a place add up to (ADR-029). The weights are not settings: these are
/// the rules that they have to keep, so that a change of a weight that breaks one fails here.
struct EvidenceTests {
    @Test("A rule that found the text is enough by itself, with no layout")
    func aRuleIsEnough() {
        #expect(Evidence.suffices([.form]))
    }

    @Test("Where a value is on the page is not a reason to cover it")
    func aPlaceIsNotEnough() {
        #expect(!Evidence.suffices([.position]))
    }

    @Test(
        "What the key says, what the value is and what its characters are are not enough alone",
        arguments: [Evidence.hint, .person, .shape])
    func aReasonWithoutAPlaceIsNotEnough(reason: Evidence) {
        // A name in a chat, a key with no value, and a string that nothing says is a value.
        #expect(!Evidence.suffices([reason]))
    }

    @Test(
        "A place and one reason more is enough: the key says it, or it is a name, or a credential",
        arguments: [Evidence.hint, .person, .shape])
    func aPlaceAndOneReasonIsEnough(reason: Evidence) {
        #expect(Evidence.suffices([.position, reason]))
    }

    @Test("More reasons than one do not take anything away")
    func moreReasonsStayEnough() {
        #expect(Evidence.suffices([.position, .hint, .person]))
        #expect(Evidence.suffices([.form, .position, .shape]))
    }

    @Test("No reasons are not enough")
    func nothingIsNotEnough() {
        #expect(!Evidence.suffices([]))
    }

    @Test("The reasons add up, each kind once")
    func total() {
        #expect(Evidence.total(of: []) == 0)
        #expect(Evidence.total(of: [.position, .hint]) == 10)
        #expect(Evidence.total(of: [.position, .hint, .person, .shape]) == 22)
        #expect(Evidence.total(of: [.form, .position]) == 14)
    }

    @Test("The weights are the ones that ADR-029 gives")
    func theWeights() {
        #expect(Evidence.form.weight == 10)
        #expect(Evidence.position.weight == 4)
        #expect(Evidence.hint.weight == 6)
        #expect(Evidence.person.weight == 6)
        #expect(Evidence.shape.weight == 6)
        #expect(Evidence.threshold == 10)
    }
}
