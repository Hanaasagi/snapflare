import Testing

@testable import SnapFlare

/// What the app does when the user opens it again (F-015): it opens Settings, unless a capture is
/// going on, and then after the capture.
@MainActor
@Suite("ReopenRouter")
struct ReopenRouterTests {
    @MainActor
    private final class Fixture {
        var isCapturing = false
        var opened = 0
        lazy var router = ReopenRouter(
            isCapturing: { [unowned self] in isCapturing },
            openSettings: { [unowned self] in opened += 1 })
    }

    @Test("opening the app again opens Settings")
    func opensSettings() {
        let fixture = Fixture()

        fixture.router.reopened()

        #expect(fixture.opened == 1)
    }

    @Test(
        "every time it is opened again, Settings is asked to open: an open window is brought forward"
    )
    func opensEachTime() {
        let fixture = Fixture()

        fixture.router.reopened()
        fixture.router.reopened()

        #expect(fixture.opened == 2)
    }

    @Test("during a capture Settings does not open")
    func waitsForTheCapture() {
        let fixture = Fixture()
        fixture.isCapturing = true

        fixture.router.reopened()

        #expect(fixture.opened == 0)
    }

    @Test("when the capture is over, Settings opens, once")
    func opensAfterTheCapture() {
        let fixture = Fixture()
        fixture.isCapturing = true
        fixture.router.reopened()

        fixture.isCapturing = false
        fixture.router.captureEnded()
        fixture.router.captureEnded()

        #expect(fixture.opened == 1)
    }

    @Test("however many times the app was opened during the capture, Settings opens once")
    func opensOnceForManyRequests() {
        let fixture = Fixture()
        fixture.isCapturing = true
        fixture.router.reopened()
        fixture.router.reopened()
        fixture.router.reopened()

        fixture.isCapturing = false
        fixture.router.captureEnded()

        #expect(fixture.opened == 1)
    }

    @Test("a capture that ends when nobody asked for Settings opens nothing")
    func nothingAsked() {
        let fixture = Fixture()

        fixture.router.captureEnded()

        #expect(fixture.opened == 0)
    }

    @Test("a call that finds another capture still going on waits for that one")
    func anotherCaptureIsStillGoingOn() {
        let fixture = Fixture()
        fixture.isCapturing = true
        fixture.router.reopened()

        // The second press of a shortcut is ignored, and its call ends at once.
        fixture.router.captureEnded()
        #expect(fixture.opened == 0)

        fixture.isCapturing = false
        fixture.router.captureEnded()
        #expect(fixture.opened == 1)
    }

    @Test("once Settings has opened after a capture, nothing is owed any more")
    func nothingOwedAfterwards() {
        let fixture = Fixture()
        fixture.isCapturing = true
        fixture.router.reopened()
        fixture.isCapturing = false
        fixture.router.captureEnded()

        fixture.router.captureEnded()
        fixture.router.reopened()

        #expect(fixture.opened == 2)
    }

    @Test("opening the app again once the capture is over does not leave an old request behind")
    func openedAgainAfterTheCaptureClearsTheRequest() {
        let fixture = Fixture()
        fixture.isCapturing = true
        fixture.router.reopened()
        fixture.isCapturing = false

        fixture.router.reopened()
        fixture.router.captureEnded()

        #expect(fixture.opened == 1)
    }
}
