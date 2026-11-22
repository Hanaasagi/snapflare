import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

@MainActor
@Suite("Popover and Settings content")
struct ContentViewTests {
    @Test("the permission block is shown while the permission is missing, and only then")
    func visibility() {
        #expect(PermissionBlockVisibility.isShown(for: .denied))
        #expect(!PermissionBlockVisibility.isShown(for: .granted))
    }

    @Test("the block goes away once the permission is granted, and comes back if it is revoked")
    func visibilityFollowsThePermission() {
        let double = PermissionDouble(granted: false)
        let state = PermissionState(permission: double.permission)
        #expect(PermissionBlockVisibility.isShown(for: state.status))

        double.setGranted(true)
        state.refresh()
        #expect(!PermissionBlockVisibility.isShown(for: state.status))

        double.setGranted(false)
        state.refresh()
        #expect(PermissionBlockVisibility.isShown(for: state.status))
    }

    @Test("the popover is 360 points wide")
    func popoverWidth() {
        #expect(ContentView.width == 360)
    }

    /// The views below `view`, all of them.
    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    @Test("the list gets the popover without 6 points of padding on each side")
    func listWidth() throws {
        let host = NSHostingView(
            rootView: ContentView(
                permission: PermissionState(permission: .fixed(.granted)),
                recents: .preview(items: PreviewRecents.items(1)), captureShortcut: "⌃⌥D"))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()

        let tile = try #require(descendants(of: host).first { $0 is RecentTileEventView })
        // The tile is the list without 4 points on each side: 348 - 8.
        #expect(tile.convert(tile.bounds, to: host).width == 340)
    }
}
