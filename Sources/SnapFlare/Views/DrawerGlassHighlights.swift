import SwiftUI

/// The light on the edge of the glass of the drawer, drawn over the sheet: a line of white a point
/// wide that follows the edge, and is brightest at the top left. See ADR-047 ("the highlights").
///
/// The system draws the glass, and the glass has an edge of its own, but it is a faint one, and
/// on Clear glass over a light window it is hardly there. A hairline of light gives the sheet the
/// edge that a pane of glass has, and that is all it does: the inside of the sheet is left as it
/// is, because anything drawn over glass makes it less clear, and clear is what it is for.
///
/// The light comes from the top left, so the line is strongest there, weakest around the middle
/// of the diagonal, and a little stronger again at the bottom right, where the edge of a thick
/// pane takes what comes through it. That is a light on an edge, not a border: it has no one
/// color and no one width, and it is gone along most of the sheet.
///
/// Nothing in it takes an event or is read by VoiceOver: it is over the glass in a view that does
/// neither (`DrawerGlassView`).
struct DrawerGlassHighlights: View {
    /// The corner radius of the sheet.
    let cornerRadius: CGFloat
    /// Whether to draw nothing: the person asked the system for less transparency, and the glass
    /// is a frosted sheet then, which light on its edge would only make glossy.
    var quiet = false

    @Environment(\.colorScheme) private var scheme

    /// How strong the line is at its brightest, as a fraction of white, in the appearance. The
    /// dark glass takes a little less: white on a dark sheet blooms, where on a light one it is
    /// what is missing.
    static func rim(for scheme: ColorScheme) -> Double {
        scheme == .dark ? 0.60 : 0.70
    }

    /// How the line falls off along the diagonal, from the top left (0) to the bottom right (1):
    /// its strength there, as a fraction of its peak.
    private static let falloff: [(location: CGFloat, strength: Double)] = [
        (0, 1), (0.30, 0.18), (0.62, 0.07), (1, 0.52),
    ]

    /// The width of the line.
    private static let width: CGFloat = 1

    var body: some View {
        if quiet {
            Color.clear
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Self.diagonal(Self.rim(for: scheme)), lineWidth: Self.width)
        }
    }

    private static func diagonal(_ peak: Double) -> LinearGradient {
        LinearGradient(
            stops: falloff.map {
                Gradient.Stop(color: .white.opacity(peak * $0.strength), location: $0.location)
            },
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Previews

/// A stand-in for the glass, which the canvas draws only for the whole drawer: a thin pane over a
/// desktop, with the line of light on it.
private struct HighlightsOnAPane: View {
    var size = CGSize(width: 600, height: 167)
    var quiet = false

    var body: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay { DrawerGlassHighlights(cornerRadius: 26, quiet: quiet) }
            .frame(width: size.width, height: size.height)
            .padding(40)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.95, green: 0.6, blue: 0.45),
                        Color(red: 0.75, green: 0.35, blue: 0.7),
                        Color(red: 0.25, green: 0.45, blue: 0.9),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

#Preview("The light on the glass") { HighlightsOnAPane() }
#Preview("The light on the glass, dark") {
    HighlightsOnAPane().environment(\.colorScheme, .dark)
}
#Preview("The light on the glass, the card of an empty drawer") {
    HighlightsOnAPane(size: CGSize(width: 400, height: 136))
}
#Preview("Quiet, for less transparency") { HighlightsOnAPane(quiet: true) }
