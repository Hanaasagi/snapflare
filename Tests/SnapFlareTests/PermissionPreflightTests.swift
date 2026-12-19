import Testing

@testable import SnapFlare

/// The line a fresh copy of the app prints when the permission guide asks it whether Screen
/// Recording is allowed (F-017), and how the guide reads it.
@Suite("PermissionPreflight")
struct PermissionPreflightTests {
    @Test("the line says true or false")
    func lines() {
        #expect(PermissionPreflight.line(granted: true) == "preflight=true")
        #expect(PermissionPreflight.line(granted: false) == "preflight=false")
    }

    @Test("what the copy printed is read back")
    func readBack() {
        #expect(PermissionPreflight.granted(inOutput: "preflight=true\n") == true)
        #expect(PermissionPreflight.granted(inOutput: "preflight=false\n") == false)
        #expect(PermissionPreflight.granted(inOutput: "preflight=true") == true)
    }

    @Test("the line is found among other lines, and around spaces")
    func amongOtherLines() {
        #expect(PermissionPreflight.granted(inOutput: "noise\npreflight=true\nmore\n") == true)
        #expect(PermissionPreflight.granted(inOutput: "  preflight=false \r\n") == false)
    }

    @Test("no answer is no answer, not false")
    func noAnswer() {
        #expect(PermissionPreflight.granted(inOutput: "") == nil)
        #expect(PermissionPreflight.granted(inOutput: "\n\n") == nil)
        #expect(PermissionPreflight.granted(inOutput: "preflight=maybe\n") == nil)
        #expect(PermissionPreflight.granted(inOutput: "xpreflight=true\n") == nil)
    }

    @Test("the argument that asks for the line is the one the launch arguments know")
    func theArgument() {
        #expect(LaunchArguments.preflight == "--preflight")
    }
}
