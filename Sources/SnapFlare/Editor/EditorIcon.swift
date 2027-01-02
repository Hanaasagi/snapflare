import SwiftUI

/// The pictures on the buttons of the editor's bars (F-005, M10.1 to M10.3): one for each tool,
/// for undo and redo, for the automatic mosaic, for the QR codes (M11.3), for the decoration, for
/// each step of the zoom, and for the two buttons that end a crop. The attribute card has six
/// more (M10.8): the solid partners of the outline of a rectangle and an ellipse and of the T of
/// the text tool, the two effects of the mosaic, and the dim of the spotlight, so that it needs
/// no word to say what a control is for. The card of a QR code has three (M11.3): copy, open the
/// address, and the chevron that shows all of a long content or less of it. The bar of the editing
/// of a selection in place has one more (M11.4): the pin. The pin and the ✕ are not only on the
/// bars: the thumbnail, the drawer and a pin on the screen use them too, so that the application
/// has one pin and one cross in all the places that have a button for them.
///
/// Each is a drawing in `Icons.xcassets`, made for this application: a square of 24 units, a
/// line of 2 units, round ends, and no color of its own. It is a template, so the button gives it
/// its color: the primary one at rest, the accent color when it is on, and dimmed when it cannot
/// be used. Only the spotlight has a second drawing, for the dark appearance, which the catalog
/// picks: a frame with its inside shaded reads the wrong way round on a dark bar.
enum EditorIcon: Hashable, Sendable {
    case tool(EditorTool)
    case undo
    case redo
    case smartMosaic
    /// The QR codes of the picture (F-019, M11.3): the big square of a code with its dot, a small
    /// one at each of two other corners and at the third, a bar and two dots between them. It is
    /// drawn after the picture that the owner chose for it, on the grid of the others (a line of
    /// 2 units, round ends), and is the same picture as on the badges over the codes.
    case qrCode
    /// The decoration of the picture: a frame round a smaller one (M10.3).
    case decorate
    case zoomOut
    case zoomIn
    /// The ✕ under a crop selection: give it up. It is also the ✕ that closes the thumbnail and
    /// the one that takes a pin off the screen.
    case cancel
    /// The ✓ under a crop selection: keep what it holds.
    case confirm
    /// A rectangle and an ellipse filled in. With the outline of the tool they are the two states
    /// of the fill of a shape (M10.8), and they are as large as the outline, so that the choice
    /// does not change the size of what is chosen.
    case solidRectangle
    case solidEllipse
    /// The T of the text tool cut out of a solid box, which is the background of a text (M10.8).
    /// The T is the T of the tool, the same size in the same place, so that the pair reads as the
    /// same letter with and without a box.
    case boxedText
    case calloutText
    /// The two styles of an arrow (M11.12): a line of even width with a solid triangle, and a
    /// band that grows to a wide neck with a head whose back is cut in. Each is the arrow itself,
    /// small, so the pair reads as one thing in two states.
    case arrowStroked
    case arrowTapered
    /// The two effects of the mosaic (M10.8): big blocks, and a square whose edge fades out.
    case pixelate
    case blur
    /// A circle with its right half solid: how dark the spotlight makes what is outside it
    /// (M10.8).
    case dim
    /// Copy what a QR code says (M11.3): two squares, one behind the other.
    case copy
    /// Open the address of a QR code (M11.3): a box with an arrow that leaves it at a corner. It
    /// is as large as the copy picture and has the same line, so that the two buttons of a card
    /// read as a pair.
    case openLink
    /// The chevron of a card (M11.3): it points down where a long content is folded, and is turned
    /// round where all of it is shown.
    case chevronDown
    /// Pin the selection to the screen (M11.4, F-020): a pin lying slanted, its cap at the top
    /// right, a neck, a plate, and the needle at the bottom left. It is the pin of the thumbnail
    /// and of the drawer as well, drawn as the other pictures of the bars are: a line of 2 units,
    /// round ends, and no fill.
    case pin

    /// How large a picture is on a button, in points. The button is a little larger.
    static let size: CGFloat = 18

    /// The name of its picture in the catalog. A tool is named after the tool, so a tool without
    /// a picture is found by a test, not by a user.
    var assetName: String {
        switch self {
        case .tool(let tool): "tool.\(tool.rawValue)"
        case .undo: "action.undo"
        case .redo: "action.redo"
        case .smartMosaic: "action.smartMosaic"
        case .qrCode: "action.qrCode"
        case .decorate: "action.decorate"
        case .zoomOut: "action.zoomOut"
        case .zoomIn: "action.zoomIn"
        case .cancel: "action.cancel"
        case .confirm: "action.confirm"
        case .solidRectangle: "fill.rectangle.solid"
        case .solidEllipse: "fill.ellipse.solid"
        case .boxedText: "fill.text.solid"
        case .calloutText: "fill.text.callout"
        case .arrowStroked: "arrow.stroked"
        case .arrowTapered: "arrow.tapered"
        case .pixelate: "effect.pixelate"
        case .blur: "effect.blur"
        case .dim: "attr.dim"
        case .copy: "action.copy"
        case .openLink: "action.openLink"
        case .chevronDown: "action.chevronDown"
        case .pin: "action.pin"
        }
    }

    /// Every picture the bars use.
    static var all: [EditorIcon] {
        EditorTool.allCases.map(EditorIcon.tool)
            + [
                .undo, .redo, .smartMosaic, .qrCode, .decorate, .zoomOut, .zoomIn, .cancel,
                .confirm,
            ]
            + [.solidRectangle, .solidEllipse, .boxedText, .calloutText, .pixelate, .blur, .dim]
            + [.arrowStroked, .arrowTapered]
            + [.copy, .openLink, .chevronDown, .pin]
    }
}

/// An icon as a view: the template, as large as `size`, in the color of what it is on.
struct EditorIconView: View {
    let icon: EditorIcon
    var size: CGFloat = EditorIcon.size

    var body: some View {
        Image(icon.assetName, bundle: .snapflare)
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

// MARK: Previews

/// Every picture, as large as it is on a button and three times as large, with its name.
private struct Gallery: View {
    private let columns = Array(repeating: GridItem(.fixed(104), spacing: 8), count: 5)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(EditorIcon.all, id: \.self) { icon in
                VStack(spacing: 6) {
                    HStack(spacing: 14) {
                        EditorIconView(icon: icon)
                        EditorIconView(icon: icon, size: EditorIcon.size * 3)
                    }
                    .frame(height: EditorIcon.size * 3)
                    Text(verbatim: icon.assetName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(.bar)
    }
}

#Preview("Icons: all of them, at the size of a button and three times as large") {
    Gallery()
}

#Preview("Icons: all of them, dark (the spotlight has a drawing of its own)") {
    Gallery()
        .preferredColorScheme(.dark)
}

/// The pairs that the attribute card chooses between, side by side as on its buttons and three
/// times as large: the T on the box must be the T of the text tool, in the same size, and the
/// solid shapes as large as their outlines.
private struct Pairs: View {
    private static let pairs: [(EditorIcon, EditorIcon)] = [
        (.tool(.rectangle), .solidRectangle), (.tool(.ellipse), .solidEllipse),
        (.tool(.text), .boxedText), (.pixelate, .blur),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Self.pairs.indices, id: \.self) { index in
                let (first, second) = Self.pairs[index]
                HStack(spacing: 18) {
                    HStack(spacing: 10) {
                        EditorIconView(icon: first)
                        EditorIconView(icon: second)
                    }
                    HStack(spacing: 18) {
                        EditorIconView(icon: first, size: EditorIcon.size * 3)
                        EditorIconView(icon: second, size: EditorIcon.size * 3)
                    }
                }
            }
        }
        .padding(16)
        .background(.bar)
    }
}

#Preview("Icons: the pairs of the attribute card, light") {
    Pairs()
}

#Preview("Icons: the pairs of the attribute card, dark") {
    Pairs()
        .preferredColorScheme(.dark)
}
