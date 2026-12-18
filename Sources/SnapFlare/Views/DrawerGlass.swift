import AppKit
import SwiftUI

/// The glass that the drawer is made of on macOS 26 and later. See F-013 and ADR-047.
///
/// The drawer is a layer that floats over whatever the user is doing, and that is what Liquid
/// Glass is for: one sheet of Regular glass, cut to the shape of the drawer, and nothing else on
/// the drawer is glass. The pictures are content and stay what they are, and the time under a
/// picture is a plain translucent capsule, because glass on glass is what the guidelines warn
/// against. There is no tint and nothing that answers the pointer: the drawer is a shelf, not a
/// control. The system's own edge on the glass is a faint one, so the sheet has the light of a
/// thick pane drawn over it (`DrawerGlassHighlights`).
///
/// Where there is no glass, because the system is older than macOS 26 or the toolchain that built
/// the app is older than Swift 6.2 (Xcode 26) and does not know the symbols, the drawer is the
/// popover material, as it was before.
enum DrawerGlass {
    /// Whether this build and this system can make the glass.
    static var isAvailable: Bool {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }

    /// A sheet of glass whose corners are `cornerRadius` large, or nil where there is no glass.
    @MainActor
    static func makeView(cornerRadius: CGFloat) -> NSView? {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                return DrawerGlassView.make(cornerRadius: cornerRadius)
            }
        #endif
        return nil
    }
}

#if compiler(>=6.2)

    /// The sheet of glass, with the light of a thick pane over it, as a view that fills what it
    /// is given.
    @available(macOS 26.0, *)
    struct DrawerGlassShell: View {
        /// The corner radius of the drawer.
        let cornerRadius: CGFloat

        /// With less transparency asked for, the system makes the glass a frosted sheet, and the
        /// light on its edge goes.
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

        var body: some View {
            Color.clear
                .glassEffect(
                    .regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .overlay {
                    DrawerGlassHighlights(cornerRadius: cornerRadius, quiet: reduceTransparency)
                }
        }
    }

    /// The hosting view of `DrawerGlassShell`. It takes no event, and it is nothing to VoiceOver:
    /// the strip over it is the one target of the pointer and the one thing that is read.
    @available(macOS 26.0, *)
    final class DrawerGlassView: NSHostingView<DrawerGlassShell> {
        /// A sheet of glass whose corners are `cornerRadius` large.
        static func make(cornerRadius: CGFloat) -> DrawerGlassView {
            let view = DrawerGlassView(rootView: DrawerGlassShell(cornerRadius: cornerRadius))
            // The size of the sheet is the drawer's, and it must not ask for another.
            view.sizingOptions = []
            return view
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // A hosting view is an accessibility group of its own, and no setter turns that off.
        override func isAccessibilityElement() -> Bool { false }
    }

#endif
