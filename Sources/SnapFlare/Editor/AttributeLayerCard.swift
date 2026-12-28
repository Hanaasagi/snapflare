import SwiftUI

/// The outline of the layer of the attributes as a SwiftUI shape: the card and its caret, one line
/// (`AttributeLayerGeometry.outline`). It is drawn half a point in from the edge of its rectangle,
/// so that a line of a point along it is inside the rectangle and is not cut at the edge of the
/// window that holds it.
struct AttributeLayerShape: Shape {
    var edge: AttributeLayerGeometry.Edge
    /// Where the tip of the caret is, from the left edge of the rectangle.
    var caretX: CGFloat

    func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: 0.5, dy: 0.5)
        let outline = AttributeLayerGeometry.outline(
            size: inner.size, edge: edge, caretX: caretX - 0.5)
        return Path(outline).offsetBy(dx: inner.minX, dy: inner.minY)
    }
}

/// The card of the layer of the attributes (M10.4): the row of the attributes of the tool that is
/// on, on a rounded card with a caret that points at the tool. The caret is on the lower edge
/// when the card is above the bar, and on the upper edge when it is under the tool; `caretX` is
/// where its tip is, from the left edge of the card.
///
/// The card is as wide as its row and 47 points high, the caret included, whichever edge the
/// caret is on, so a card that turns over does not change size.
struct AttributeLayerCard: View {
    @ObservedObject var state: EditorState
    var edge: AttributeLayerGeometry.Edge = .above
    var caretX: CGFloat = 80

    @Environment(\.colorScheme) private var colorScheme

    /// White in the light appearance. In the dark one the color of the window, which is lighter
    /// than the color that controls and content have there, so that the card is raised above
    /// what is under it, as the bar is.
    private var fill: Color {
        Color(nsColor: colorScheme == .dark ? .windowBackgroundColor : .controlBackgroundColor)
    }

    var body: some View {
        row
            .padding(.horizontal, 12)
            .frame(height: AttributeLayerGeometry.cardHeight)
            .padding(edge == .above ? .bottom : .top, AttributeLayerGeometry.caretHeight)
            .background {
                AttributeLayerShape(edge: edge, caretX: caretX)
                    .fill(fill)
            }
            .overlay {
                AttributeLayerShape(edge: edge, caretX: caretX)
                    .stroke(Color.primary.opacity(0.18), lineWidth: 1)
            }
            .fixedSize()
    }

    @ViewBuilder private var row: some View {
        if case .watermark = state.attributes {
            WatermarkCard(state: state)
        } else {
            EditorAttributeBar(state: state)
        }
    }
}
