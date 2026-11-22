import Testing

@testable import SnapFlare

@MainActor
@Suite("PermissionPrimaryAction")
struct PermissionPrimaryActionTests {
    @Test("Request Permission is the main button until the user has tried something")
    func requestFirst() {
        #expect(PermissionPrimaryAction.current(showsRestartHint: false) == .request)
    }

    @Test("Open System Settings is the main button once the restart hint is shown")
    func openSettingsAfterATry() {
        #expect(PermissionPrimaryAction.current(showsRestartHint: true) == .openSettings)
    }

    @Test("the main button follows the real state: a try that does not grant moves it")
    func followsTheState() {
        let state = PermissionState(permission: .fixed(.denied))
        #expect(
            PermissionPrimaryAction.current(showsRestartHint: state.showsRestartHint) == .request)

        state.requestAccess()

        #expect(
            PermissionPrimaryAction.current(showsRestartHint: state.showsRestartHint)
                == .openSettings)
    }

    @Test("opening System Settings moves it the same way")
    func followsOpeningSystemSettings() {
        let state = PermissionState(permission: .fixed(.denied))

        state.openSystemSettings()

        #expect(
            PermissionPrimaryAction.current(showsRestartHint: state.showsRestartHint)
                == .openSettings)
    }

    @Test("a grant puts it back")
    func aGrantResetsIt() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)
        state.requestAccess()
        #expect(state.showsRestartHint)

        double.setGranted(true)
        state.refresh()

        #expect(
            PermissionPrimaryAction.current(showsRestartHint: state.showsRestartHint) == .request)
    }
}
