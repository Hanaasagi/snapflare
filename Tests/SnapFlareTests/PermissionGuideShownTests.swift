import Foundation
import Testing

@testable import SnapFlare

/// The note that says the permission guide has appeared (F-017). These tests use a `UserDefaults`
/// suite of their own, never the real preferences of the app.
@Suite("PermissionGuideShown")
struct PermissionGuideShownTests {
    @Test("with nothing stored the guide has not appeared")
    func nothingStored() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown == false)
    }

    @Test("marking it is seen at once, and by the next launch")
    func roundTrip() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.markPermissionGuideShown()

        #expect(preferences.permissionGuideShown)
        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown)
    }

    @Test("it is kept under the name the spec gives it")
    func keyName() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        AppPreferences(defaults: temporary.defaults).markPermissionGuideShown()

        #expect(temporary.defaults.object(forKey: "permissionGuideShown") as? Bool == true)
        #expect(AppPreferences.permissionGuideShownKey == "permissionGuideShown")
    }

    @Test("a stored value is read, and a value that is not a Boolean counts as not shown")
    func storedValues() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }

        temporary.defaults.set(true, forKey: "permissionGuideShown")
        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown)

        temporary.defaults.set("yes", forKey: "permissionGuideShown")
        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown == false)

        temporary.defaults.set(Data([1]), forKey: "permissionGuideShown")
        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown == false)
    }

    @Test("marking it again changes nothing")
    func markedTwice() {
        let temporary = TemporaryDefaults()
        defer { temporary.remove() }
        let preferences = AppPreferences(defaults: temporary.defaults)

        preferences.markPermissionGuideShown()
        preferences.markPermissionGuideShown()

        #expect(preferences.permissionGuideShown)
        #expect(AppPreferences(defaults: temporary.defaults).permissionGuideShown)
    }
}
