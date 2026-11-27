import AppKit
import Testing

@testable import SnapFlare

/// Stands in for the system calls of the overlay Space.
@MainActor
private final class FakeBackend: OverlaySpaceBackend {
    var events: [String] = []

    func createSpace(level: Int32) -> UInt64? {
        events.append("create(level \(level))")
        return 100
    }

    func add(windowNumber: Int, to space: UInt64) {
        events.append("add(\(windowNumber))")
    }

    func destroy(space: UInt64) {
        events.append("destroy")
    }
}

@MainActor
struct ThumbnailPinningTests {
    /// The overlay Space is not enough on its own. The probe tile that had no window properties
    /// vanished over a full-screen app, so both strategies keep these (ADR-014).
    @Test("both strategies put the panel above full-screen apps and on every desktop")
    func windowProperties() {
        let strategies: [any ThumbnailPinning] = [
            PublicWindowPinning(),
            OverlaySpacePinning(space: OverlaySpace(backend: nil, level: 100)),
        ]

        for strategy in strategies {
            #expect(strategy.level == .screenSaver)
            #expect(
                strategy.collectionBehavior == [
                    .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
                ])
        }
    }

    @Test("a pin floats at the window level that menus and the menu bar are above")
    func pinWindowProperties() {
        let strategies: [any ThumbnailPinning] = [
            PublicWindowPinning(level: .floating),
            OverlaySpacePinning(space: OverlaySpace(backend: nil, level: 0), level: .floating),
        ]

        for strategy in strategies {
            #expect(strategy.level == .floating)
            #expect(
                strategy.collectionBehavior == [
                    .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
                ])
        }
    }

    @Test("the pin strategy moves the window into a Space at level 0, not the thumbnails' Space")
    func pinsGoIntoTheirOwnSpace() {
        let backend = FakeBackend()
        let pinning = OverlaySpacePinning(
            space: OverlaySpace(backend: backend, level: 0), level: .floating)

        pinning.pin(windowNumber: 42)

        #expect(backend.events == ["create(level 0)", "add(42)"])
    }

    @Test("the overlay strategy moves the window into the overlay Space")
    func overlayMovesTheWindow() {
        let backend = FakeBackend()
        let pinning = OverlaySpacePinning(space: OverlaySpace(backend: backend, level: 100))

        pinning.pin(windowNumber: 42)

        #expect(backend.events == ["create(level 100)", "add(42)"])
    }

    @Test("quitting destroys the overlay Space")
    func quittingDestroysTheSpace() {
        let backend = FakeBackend()
        let pinning = OverlaySpacePinning(space: OverlaySpace(backend: backend, level: 100))
        pinning.pin(windowNumber: 42)

        pinning.tearDown()

        #expect(backend.events.last == "destroy")
    }

    @Test("the overlay strategy does not create a Space for an app that never pinned")
    func quittingWithoutPinning() {
        let backend = FakeBackend()
        OverlaySpacePinning(space: OverlaySpace(backend: backend, level: 100)).tearDown()

        #expect(backend.events.isEmpty)
    }
}
