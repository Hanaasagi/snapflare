import SwiftUI

/// The pictures on the buttons of the editor's bars (F-005, M10.1 to M10.3): one for each tool,
/// for undo and redo, for the automatic mosaic, for the decoration, for each step of the zoom,
/// and for the two buttons that end a crop.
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
    /// The decoration of the picture: a frame round a smaller one (M10.3).
    case decorate
    case zoomOut
    case zoomIn
    /// The ✕ under a crop selection: give it up.
    case cancel
    /// The ✓ under a crop selection: keep what it holds.
    case confirm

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
        case .decorate: "action.decorate"
        case .zoomOut: "action.zoomOut"
        case .zoomIn: "action.zoomIn"
        case .cancel: "action.cancel"
        case .confirm: "action.confirm"
        }
    }

    /// Every picture the bars use.
    static var all: [EditorIcon] {
        EditorTool.allCases.map(EditorIcon.tool)
            + [.undo, .redo, .smartMosaic, .decorate, .zoomOut, .zoomIn, .cancel, .confirm]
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
