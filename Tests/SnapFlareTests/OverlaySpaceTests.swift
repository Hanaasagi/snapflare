import Testing

@testable import SnapFlare

/// Stands in for the system calls. Everything `OverlaySpace` asks of the system is written to
/// `events`.
@MainActor
private final class FakeBackend: OverlaySpaceBackend {
    var events: [String] = []
    var refusesToCreate = false
    private var nextSpace: UInt64 = 100

    func createSpace(level: Int32) -> UInt64? {
        guard !refusesToCreate else {
            events.append("create(level \(level)) refused")
            return nil
        }
        let space = nextSpace
        nextSpace += 1
        events.append("create(level \(level)) -> \(space)")
        return space
    }

    func add(windowNumber: Int, to space: UInt64) {
        events.append("add(\(windowNumber)) to \(space)")
    }

    func destroy(space: UInt64) {
        events.append("destroy(\(space))")
    }
}

@MainActor
struct OverlaySpaceTests {
    @Test("nothing is created before the first window comes")
    func createsNothingUpFront() {
        let backend = FakeBackend()
        _ = OverlaySpace(backend: backend, level: 100)

        #expect(backend.events.isEmpty)
    }

    @Test("the first window creates the Space at level 100 and goes into it")
    func firstWindowCreatesTheSpace() {
        let backend = FakeBackend()
        let space = OverlaySpace(backend: backend, level: 100)

        #expect(space.add(windowNumber: 7))
        #expect(backend.events == ["create(level 100) -> 100", "add(7) to 100"])
    }

    @Test("later windows share the one Space")
    func laterWindowsShareTheSpace() {
        let backend = FakeBackend()
        let space = OverlaySpace(backend: backend, level: 100)

        #expect(space.add(windowNumber: 7))
        #expect(space.add(windowNumber: 8))
        #expect(
            backend.events == ["create(level 100) -> 100", "add(7) to 100", "add(8) to 100"])
    }

    @Test("a Space is created at the level it was made for")
    func createsTheSpaceAtItsLevel() {
        let backend = FakeBackend()
        let space = OverlaySpace(backend: backend, level: 0)

        #expect(space.level == 0)
        #expect(space.add(windowNumber: 7))
        #expect(backend.events == ["create(level 0) -> 100", "add(7) to 100"])
    }

    @Test("two Spaces on one backend are two Spaces, and one is destroyed without the other")
    func spacesAreIndependent() {
        let backend = FakeBackend()
        let thumbnails = OverlaySpace(backend: backend, level: 100)
        let pins = OverlaySpace(backend: backend, level: 0)

        _ = thumbnails.add(windowNumber: 7)
        _ = pins.add(windowNumber: 8)
        pins.destroy()
        _ = thumbnails.add(windowNumber: 9)

        #expect(
            backend.events == [
                "create(level 100) -> 100", "add(7) to 100",
                "create(level 0) -> 101", "add(8) to 101",
                "destroy(101)",
                "add(9) to 100",
            ])
    }

    @Test("the app's Spaces: the thumbnails' at level 100 and the pins' at level 0")
    func appSpaces() {
        #expect(OverlaySpace.shared.level == 100)
        #expect(OverlaySpace.pins.level == 0)
        #expect(OverlaySpace.shared !== OverlaySpace.pins)
    }

    @Test("without the system calls a window is not added, and nothing breaks")
    func missingSystemCalls() {
        let space = OverlaySpace(backend: nil, level: 100)

        #expect(!space.add(windowNumber: 7))
        space.destroy()
    }

    @Test("a Space the system refused to create is not asked for again")
    func refusalIsFinal() {
        let backend = FakeBackend()
        backend.refusesToCreate = true
        let space = OverlaySpace(backend: backend, level: 100)

        #expect(!space.add(windowNumber: 7))
        backend.refusesToCreate = false
        #expect(!space.add(windowNumber: 8))
        #expect(backend.events == ["create(level 100) refused"])
    }

    @Test("a refused Space has nothing to destroy")
    func refusedSpaceIsNotDestroyed() {
        let backend = FakeBackend()
        backend.refusesToCreate = true
        let space = OverlaySpace(backend: backend, level: 100)

        _ = space.add(windowNumber: 7)
        space.destroy()

        #expect(backend.events == ["create(level 100) refused"])
    }

    @Test("destroying removes the Space, once")
    func destroysOnce() {
        let backend = FakeBackend()
        let space = OverlaySpace(backend: backend, level: 100)
        _ = space.add(windowNumber: 7)

        space.destroy()
        space.destroy()

        #expect(
            backend.events == ["create(level 100) -> 100", "add(7) to 100", "destroy(100)"])
    }

    @Test("destroying before any window comes does nothing")
    func destroyingAnUnusedSpace() {
        let backend = FakeBackend()
        OverlaySpace(backend: backend, level: 100).destroy()

        #expect(backend.events.isEmpty)
    }

    @Test("once destroyed, no new Space is created")
    func noSpaceAfterDestroy() {
        let backend = FakeBackend()
        let space = OverlaySpace(backend: backend, level: 100)
        _ = space.add(windowNumber: 7)
        space.destroy()

        #expect(!space.add(windowNumber: 8))
        #expect(
            backend.events == ["create(level 100) -> 100", "add(7) to 100", "destroy(100)"])
    }

    /// The canary for macOS updates. The calls are private and Apple promises nothing about them,
    /// so this fails the day one of them is gone. It only looks the calls up: it creates no Space
    /// and touches no window. Whether they do the right thing on screen is for the L4 steps of
    /// F-004.
    @Test("every private system call the Space needs exists on this macOS")
    func systemCallsExist() {
        #expect(SkyLightBackend.load() != nil)
    }
}
