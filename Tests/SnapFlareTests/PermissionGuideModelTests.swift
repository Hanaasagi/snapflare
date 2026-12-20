import Testing

@testable import SnapFlare

@Suite("PermissionGuideModel")
struct PermissionGuideModelTests {
    private static let withDrag = PermissionGuideVersion(majorVersion: 26, minorVersion: 6)
    private static let withoutDrag = PermissionGuideVersion(majorVersion: 27, minorVersion: 3)

    @Test("the card starts by saying to turn the switch on")
    func startsAtA() {
        #expect(PermissionGuideModel(version: Self.withDrag).step == .turnOn)
        #expect(PermissionGuideModel(version: Self.withoutDrag).step == .turnOn)
    }

    @Test("a user who does not find the app is sent to the drag, or to the plus button")
    func notListed() {
        var withDrag = PermissionGuideModel(version: Self.withDrag)
        withDrag.userFoundNothing()
        #expect(withDrag.step == .drag)
        var withoutDrag = PermissionGuideModel(version: Self.withoutDrag)
        withoutDrag.userFoundNothing()
        #expect(withoutDrag.step == .clickPlus)
    }

    @Test("not finding the app, said again on B or on C, changes nothing")
    func notListedAgain() {
        var drag = PermissionGuideModel(version: Self.withDrag)
        drag.userFoundNothing()
        var plus = PermissionGuideModel(version: Self.withoutDrag)
        plus.userFoundNothing()
        for var model in [drag, plus] {
            let before = model.step
            model.userFoundNothing()
            #expect(model.step == before, "from \(before)")
        }
    }

    @Test("beginning again takes the card back to A")
    func startOver() {
        var model = PermissionGuideModel(version: Self.withDrag)
        model.userFoundNothing()
        model.startOver()
        #expect(model.step == .turnOn)
        // And from A it stays at A.
        model.startOver()
        #expect(model.step == .turnOn)
    }
}
