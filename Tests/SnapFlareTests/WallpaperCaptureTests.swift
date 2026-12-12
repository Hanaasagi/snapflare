import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

/// The part of taking the picture of the wallpaper that can be tested without the screen
/// (F-005, M10.3): that it does nothing without the permission. The capture itself needs a real
/// Mac with the permission, and is for the L4 steps.
@Suite("WallpaperCapture")
struct WallpaperCaptureTests {
    @Test(
        "without the Screen Recording permission there is no wallpaper, and the system is not asked"
    )
    func withoutThePermission() async {
        let capture = WallpaperCapture.live(hasAccess: { false })
        #expect(await capture.capture(nil) == nil)
        #expect(await capture.capture(CGMainDisplayID()) == nil)
        #expect(await capture.capture(0) == nil)
    }

    @Test("the permission is looked at every time, so that granting it takes effect at once")
    func permissionIsLookedAtEachTime() async {
        let looked = LockedCount()
        let capture = WallpaperCapture.live(hasAccess: {
            looked.increment()
            return false
        })
        _ = await capture.capture(nil)
        _ = await capture.capture(nil)
        #expect(looked.value == 2)
    }

    /// A count that the closure of a `@Sendable` function can change.
    private final class LockedCount: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0

        func increment() {
            lock.lock()
            defer { lock.unlock() }
            count += 1
        }

        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }
    }
}
