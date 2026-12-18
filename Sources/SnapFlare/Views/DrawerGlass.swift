import AppKit
import SwiftUI

/// The glass that the drawer is made of on macOS 26 and later. See F-013 and ADR-047.
///
/// The drawer is a layer that floats over whatever the user is doing, and that is what Liquid
/// Glass is for: one sheet of glass, cut to the shape of the drawer, and nothing else on the
/// drawer is glass. The pictures are content and stay what they are, and the time under a
/// picture is a plain capsule, because glass on glass is what the guidelines warn against. There
/// is no tint and nothing that answers the pointer: the drawer is a shelf, not a control.
///
/// The system makes two glasses (`Style`). The strip of pictures is on Clear glass, which is not
/// frosted: the desktop is seen through it, and the drawer is a light thing over it. Clear glass
/// does not adapt to what is behind it, as Regular glass does, so the words on the strip are on
/// plates of their own (`DrawerTileContent`). The card of an empty drawer is all words and no
/// picture, and they must read over any desktop, so it is on Regular glass.
///
/// The system's own edge on the glass is a faint one, so the sheet has a hairline of light on its
/// edge (`DrawerGlassHighlights`) and nothing else over it.
///
/// Where there is no glass, because the system is older than macOS 26 or the toolchain that built
/// the app is older than Swift 6.2 (Xcode 26) and does not know the symbols, the drawer is the
/// popover material, as it was before.
enum DrawerGlass {
    /// Which of the two glasses of the system a sheet is.
    enum Style: Equatable {
        /// See-through: the desktop is seen through it, blurred. For what has only pictures on it.
        case clear
        /// Frosted, and light or dark by what is behind it. For what has words on it.
        case regular
    }

    /// Whether this build and this system can make the glass.
    static var isAvailable: Bool {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }

    /// The glass of a drawer: Regular for the card of an empty one, which is words, and Clear
    /// for the strip of pictures.
    static func style(isEmpty: Bool) -> Style {
        isEmpty ? .regular : .clear
    }

    /// A sheet of Clear glass whose corners are `cornerRadius` large, or nil where there is no
    /// glass.
    @MainActor
    static func makeView(cornerRadius: CGFloat) -> (any DrawerGlassSheet)? {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                return DrawerGlassView.make(cornerRadius: cornerRadius)
            }
        #endif
        return nil
    }
}

/// A sheet of glass as the drawer holds it: a view whose glass can be changed.
@MainActor
protocol DrawerGlassSheet: NSView {
    var style: DrawerGlass.Style { get set }
}

#if compiler(>=6.2)

    @available(macOS 26.0, *)
    extension DrawerGlass.Style {
        /// The glass of the system that this is.
        var glass: Glass {
            switch self {
            case .clear: .clear
            case .regular: .regular
            }
        }
    }

    /// The sheet of glass, with the hairline of light on its edge over it, as a view that fills
    /// what it is given.
    @available(macOS 26.0, *)
    struct DrawerGlassShell: View {
        /// The corner radius of the drawer.
        let cornerRadius: CGFloat
        var style = DrawerGlass.Style.clear

        /// With less transparency asked for, the system makes the glass a frosted sheet, and the
        /// light on its edge goes.
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

        var body: some View {
            Color.clear
                .glassEffect(
                    style.glass,
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
                .overlay {
                    DrawerGlassHighlights(cornerRadius: cornerRadius, quiet: reduceTransparency)
                }
        }
    }

    /// The hosting view of `DrawerGlassShell`. It takes no event, and it is nothing to VoiceOver:
    /// the strip over it is the one target of the pointer and the one thing that is read.
    @available(macOS 26.0, *)
    final class DrawerGlassView: NSHostingView<DrawerGlassShell>, DrawerGlassSheet {
        /// A sheet of glass whose corners are `cornerRadius` large.
        static func make(
            cornerRadius: CGFloat, style: DrawerGlass.Style = .clear
        ) -> DrawerGlassView {
            let view = DrawerGlassView(
                rootView: DrawerGlassShell(cornerRadius: cornerRadius, style: style))
            // The size of the sheet is the drawer's, and it must not ask for another.
            view.sizingOptions = []
            return view
        }

        /// The glass the sheet is. The sheet is the other glass at once when this is set.
        var style: DrawerGlass.Style {
            get { rootView.style }
            set {
                guard newValue != rootView.style else { return }
                rootView.style = newValue
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        // A hosting view is an accessibility group of its own, and no setter turns that off.
        override func isAccessibilityElement() -> Bool { false }
    }

#endif
