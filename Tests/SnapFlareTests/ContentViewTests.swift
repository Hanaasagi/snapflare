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

    /// The size the Settings content asks for, in the given state of the permission.
    private func settingsSize(granted: Bool) -> CGSize {
        let state = PermissionState(permission: .fixed(granted ? .granted : .denied))
        return NSHostingView(rootView: SettingsView(permission: state)).fittingSize
    }

    @Test("Settings shows the status row when the permission is granted, not an empty window")
    func settingsShowsTheStatusWhenGranted() {
        // What the content would measure if the row were not there: only its padding.
        let empty = NSHostingView(rootView: Color.clear.padding().frame(width: 320)).fittingSize

        let granted = settingsSize(granted: true)

        #expect(granted.width == 320)
        #expect(granted.height > empty.height)
    }

    @Test("Settings shows more when the permission is missing: the explanation and the buttons")
    func settingsShowsMoreWhenDenied() {
        let granted = settingsSize(granted: true)
        let denied = settingsSize(granted: false)

        #expect(denied.width == 320)
        #expect(denied.height > granted.height)
    }
}
