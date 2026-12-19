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

    @Test("not finding the app is said in A only")
    func notListedOnlyFromA() {
        var drag = PermissionGuideModel(version: Self.withDrag)
        drag.userFoundNothing()
        var plus = PermissionGuideModel(version: Self.withoutDrag)
        plus.userFoundNothing()
        var allowed = PermissionGuideModel(version: Self.withDrag)
        allowed.permissionReading(granted: true)
        for var model in [drag, plus, allowed] {
            let before = model.step
            model.userFoundNothing()
            #expect(model.step == before, "from \(before)")
        }
    }

    @Test("a reading that says the permission is there ends at D, from A, B and C")
    func readingGranted() {
        var fromA = PermissionGuideModel(version: Self.withDrag)
        fromA.permissionReading(granted: true)
        #expect(fromA.step == .allowed)
        #expect(!fromA.isWaiting)
        var fromB = PermissionGuideModel(version: Self.withDrag)
        fromB.userFoundNothing()
        fromB.permissionReading(granted: true)
        #expect(fromB.step == .allowed)
        var fromC = PermissionGuideModel(version: Self.withoutDrag)
        fromC.userFoundNothing()
        fromC.permissionReading(granted: true)
        #expect(fromC.step == .allowed)
    }

    @Test("a reading that says there is no permission changes nothing")
    func readingNotGranted() {
        var model = PermissionGuideModel(version: Self.withDrag)
        model.permissionReading(granted: false)
        #expect(model.step == .turnOn)
        model.userFoundNothing()
        model.permissionReading(granted: false)
        #expect(model.step == .drag)
        #expect(model.isWaiting)
    }

    @Test("the card does not go back from D when a later reading says no")
    func allowedStays() {
        var model = PermissionGuideModel(version: Self.withDrag)
        model.permissionReading(granted: true)
        model.permissionReading(granted: false)
        #expect(model.step == .allowed)
    }

    @Test("the user who says the switch is on gets to D, from A, B and C")
    func userTurnedItOn() {
        var fromA = PermissionGuideModel(version: Self.withDrag)
        fromA.userTurnedItOn()
        #expect(fromA.step == .allowed)
        var fromB = PermissionGuideModel(version: Self.withDrag)
        fromB.userFoundNothing()
        fromB.userTurnedItOn()
        #expect(fromB.step == .allowed)
        var fromC = PermissionGuideModel(version: Self.withoutDrag)
        fromC.userFoundNothing()
        fromC.userTurnedItOn()
        #expect(fromC.step == .allowed)
    }

    @Test("beginning again takes the card back to A")
    func startOver() {
        var model = PermissionGuideModel(version: Self.withDrag)
        model.userFoundNothing()
        model.startOver()
        #expect(model.step == .turnOn)
        model.permissionReading(granted: true)
        model.startOver()
        #expect(model.step == .turnOn)
        #expect(model.isWaiting)
    }

    @Test("the guide waits for the permission in A, B and C, and not in D")
    func isWaiting() {
        var model = PermissionGuideModel(version: Self.withDrag)
        #expect(model.isWaiting)
        model.userFoundNothing()
        #expect(model.isWaiting)
        model.userTurnedItOn()
        #expect(!model.isWaiting)
    }
}
