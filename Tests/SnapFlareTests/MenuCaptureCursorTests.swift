import AppKit
import Testing

@testable import SnapFlare

/// What the menu's early crosshair did, in place of the front and the cursor: a real front and a
/// real cursor need the screen.
@MainActor
private final class FrontWorld {
    var front: Int32?
    var permission = true
    var asks = 0
    var restored: [Int32] = []
}

@MainActor
@Suite("MenuCaptureCursor")
struct MenuCaptureCursorTests {
    private func make(front: Int32? = 42, own: Int32 = 7) -> (
        MenuCaptureCursor, AppliedCursors, FakeRepeater, FrontWorld
    ) {
        let world = FrontWorld()
        world.front = front
        let applied = AppliedCursors()
        let timer = FakeRepeater()
        let cursor = MenuCaptureCursor(
            keeper: CursorKeeper(apply: applied.apply, repeater: timer.repeater),
            hasPermission: { world.permission },
            front: { world.front },
            own: own,
            askFront: { world.asks += 1 },
            restore: { world.restored.append($0) })
        return (cursor, applied, timer, world)
    }

    @Test("the kinds that show a region's crosshair, and the ones that do not")
    func showsCrosshair() {
        #expect(MenuCaptureCursor.showsCrosshair(for: .region, quickEdit: false))
        #expect(MenuCaptureCursor.showsCrosshair(for: .scroll, quickEdit: false))
        #expect(MenuCaptureCursor.showsCrosshair(for: .fullScreen, quickEdit: true))
        #expect(!MenuCaptureCursor.showsCrosshair(for: .fullScreen, quickEdit: false))
        #expect(!MenuCaptureCursor.showsCrosshair(for: .window, quickEdit: true))
    }

    @Test("begin asks for the front and holds the crosshair; end gives the front back")
    func beginAndEnd() {
        let (cursor, applied, timer, world) = make(front: 42, own: 7)

        cursor.begin()

        #expect(world.asks == 1)
        #expect(applied.all.count == 1)
        #expect(applied.all.first === NSCursor.crosshair)
        #expect(timer.isRunning)

        // The capture is over and this app still has the front: the app from before gets it back.
        world.front = 7
        cursor.end()

        #expect(world.restored == [42])
        #expect(!timer.isRunning)
    }

    @Test("end does not take the front from an app the user moved to")
    func endWhenTheUserMovedOn() {
        let (cursor, _, _, world) = make(front: 42, own: 7)

        cursor.begin()
        world.front = 99
        cursor.end()

        #expect(world.restored.isEmpty)
    }

    @Test("when this app was in front already, there is nobody to give the front back to")
    func endWhenThisAppWasInFront() {
        let (cursor, _, _, world) = make(front: 7, own: 7)

        cursor.begin()
        cursor.end()

        #expect(world.asks == 1)
        #expect(world.restored.isEmpty)
    }

    @Test("with no permission the pointer is left to the alert and the guide")
    func noPermission() {
        let (cursor, applied, timer, world) = make()
        world.permission = false

        cursor.begin()
        cursor.end()

        #expect(world.asks == 0)
        #expect(applied.all.isEmpty)
        #expect(!timer.isRunning)
        #expect(world.restored.isEmpty)
    }

    @Test("end without begin does nothing")
    func endWithoutBegin() {
        let (cursor, applied, timer, world) = make()

        cursor.end()

        #expect(applied.all.isEmpty)
        #expect(!timer.isRunning)
        #expect(world.restored.isEmpty)
    }
}
