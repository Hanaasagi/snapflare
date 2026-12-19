import Testing

@testable import SnapFlare

/// What the command line asks of a start, and what a start does first because of it (F-017,
/// F-018).
@Suite("LaunchArguments")
struct LaunchArgumentsTests {
    @Test("an ordinary start asks for nothing")
    func ordinary() {
        #expect(
            LaunchArguments(commandLine: ["/Applications/SnapFlare.app/Contents/MacOS/SnapFlare"])
                == LaunchArguments())
        #expect(LaunchArguments(commandLine: []) == LaunchArguments())
    }

    @Test("--preflight asks to answer about the permission and quit")
    func preflight() {
        let arguments = LaunchArguments(commandLine: ["SnapFlare", "--preflight"])

        #expect(arguments.isPreflight)
        #expect(!arguments.waitsForLock)
    }

    @Test("--wait-for-lock asks to wait for the copy that is quitting")
    func waitForLock() {
        let arguments = LaunchArguments(commandLine: ["SnapFlare", "--wait-for-lock"])

        #expect(arguments.waitsForLock)
        #expect(!arguments.isPreflight)
    }

    @Test("the program, which comes first, is never read as an argument")
    func theProgramIsNotAnArgument() {
        #expect(LaunchArguments(commandLine: ["--preflight"]) == LaunchArguments())
        #expect(LaunchArguments(commandLine: ["--wait-for-lock"]) == LaunchArguments())
    }

    @Test("arguments the system adds are left alone")
    func systemArguments() {
        let arguments = LaunchArguments(
            commandLine: ["SnapFlare", "-psn_0_12345", "-NSDocumentRevisionsDebugMode", "YES"])

        #expect(arguments == LaunchArguments())
    }

    @Test("the two can come together, in any order")
    func both() {
        let arguments = LaunchArguments(
            commandLine: ["SnapFlare", "--wait-for-lock", "--preflight"])

        #expect(arguments == LaunchArguments(isPreflight: true, waitsForLock: true))
    }

    // MARK: What a start does first

    @Test("an ordinary start goes through the guard, and does not wait for the copy it finds")
    func ordinaryPlan() {
        #expect(StartupPlan(LaunchArguments()) == .guarded(waitsForLock: false))
    }

    @Test("a start that the app made waits for the copy that is quitting")
    func relaunchPlan() {
        #expect(
            StartupPlan(LaunchArguments(waitsForLock: true)) == .guarded(waitsForLock: true))
    }

    @Test("a question about the permission is answered before the guard, whatever else is asked")
    func preflightComesBeforeTheGuard() {
        #expect(StartupPlan(LaunchArguments(isPreflight: true)) == .answerPreflight)
        #expect(
            StartupPlan(LaunchArguments(isPreflight: true, waitsForLock: true))
                == .answerPreflight)
    }
}
