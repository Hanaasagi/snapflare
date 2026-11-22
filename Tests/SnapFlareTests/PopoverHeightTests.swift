import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The popover as it was before Settings had a place in it (F-007, M1.3): the same pieces, with
/// "Quit" alone in the last row. It is the yardstick: the popover with Settings next to Quit has to
/// be as tall as this one in every state. The pieces are the real ones, so a change to them moves
/// both alike and only the last row is being compared.
private struct QuitOnlyPopover: View {
    @ObservedObject var permission: PermissionState
    @ObservedObject var recents: RecentShotsState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if PermissionBlockVisibility.isShown(for: permission.status) {
                PermissionStatusView(state: permission)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                Divider()
            }
            RecentShotsView(state: recents, shortcut: "⌃⌥D")
                .padding(.horizontal, 6)
            Divider()
            Button {
            } label: {
                Text("menu.quit", bundle: .snapflare)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: ContentView.width)
    }
}

/// Settings and Quit share one row, so the popover is no taller than it was with Quit alone. The
/// views are measured in a hosting view that is never shown: no window.
///
/// For reference, the popover measured this way at the commit before Settings had a place in it
/// (6791f40, macOS 26.6.2) was 168, 290 and 378 points tall with the permission granted and 0, 1
/// and 5 screenshots, and 283, 405 and 493 with it missing. These are not the heights of the
/// popover window, which F-007 gives (163, 286, 374; 274, 397, 485): that is another way of
/// measuring, and a few points less.
@MainActor
@Suite("Popover height")
struct PopoverHeightTests {
    /// One row of the permission and the recent screenshots: what the popover is showing.
    private struct State {
        let name: String
        let permission: () -> PermissionState
        let items: Int
    }

    private static func denied(afterATry: Bool) -> PermissionState {
        let state = PermissionState(permission: .fixed(.denied))
        if afterATry { state.requestAccess() }
        return state
    }

    private static let states: [State] = [
        State(
            name: "granted, empty", permission: { PermissionState(permission: .fixed(.granted)) },
            items: 0),
        State(
            name: "granted, 1", permission: { PermissionState(permission: .fixed(.granted)) },
            items: 1),
        State(
            name: "granted, 5", permission: { PermissionState(permission: .fixed(.granted)) },
            items: 5),
        State(name: "denied, empty", permission: { denied(afterATry: false) }, items: 0),
        State(name: "denied, 1", permission: { denied(afterATry: false) }, items: 1),
        State(name: "denied, 5", permission: { denied(afterATry: false) }, items: 5),
        State(name: "denied after a try, 5", permission: { denied(afterATry: true) }, items: 5),
    ]

    private func contentSize(of state: State) -> CGSize {
        NSHostingView(
            rootView: ContentView(
                permission: state.permission(),
                recents: .preview(items: PreviewRecents.items(state.items)), captureShortcut: "⌃⌥D")
        ).fittingSize
    }

    private func quitOnlySize(of state: State) -> CGSize {
        NSHostingView(
            rootView: QuitOnlyPopover(
                permission: state.permission(),
                recents: .preview(items: PreviewRecents.items(state.items)))
        ).fittingSize
    }

    @Test("with Settings next to Quit the popover is as tall as with Quit alone, in every state")
    func sameHeightAsBefore() {
        for state in Self.states {
            let now = contentSize(of: state)
            let before = quitOnlySize(of: state)

            #expect(now.height == before.height, "\(state.name)")
            #expect(now.width == before.width, "\(state.name)")
        }
    }

    @Test("the yardstick is not measuring nothing: each state is taller than the one before it")
    func yardstickMeasuresSomething() {
        // Empty < 1 < 5 for the same permission, and the permission block adds height.
        let granted = [0, 1, 2].map { quitOnlySize(of: Self.states[$0]).height }
        let denied = [3, 4, 5].map { quitOnlySize(of: Self.states[$0]).height }

        #expect(granted == granted.sorted() && Set(granted).count == 3)
        #expect(denied == denied.sorted() && Set(denied).count == 3)
        #expect(zip(granted, denied).allSatisfy { $0 < $1 })
    }

    @Test("the popover is no wider than it was")
    func width() {
        #expect(contentSize(of: Self.states[0]).width == 360)
    }
}
