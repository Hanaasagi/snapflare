import SwiftUI

/// How strong each layer of the light on the glass of the drawer is, as a fraction of white (or,
/// for the shade, of black), in the light appearance and in the dark one. See ADR-047 and
/// `DrawerGlassHighlights`.
///
/// The dark glass is quieter in every layer: white on a dark sheet blooms, where on a light one it
/// is what is missing. The rim is the strongest layer, because it is what says that there is an
/// edge, and the sheen the quietest, because it covers the most.
struct DrawerGlassLook: Equatable {
    /// The thin line along the edge, at its strongest.
    var rim: Double
    /// The band inside the edge, soft, that makes the pane look thick, at its strongest.
    var glow: Double
    /// The reflection over the top of the sheet, at its strongest, at the top.
    var sheen: Double
    /// The darkening of the lower half of the sheet, at its strongest, at the bottom.
    var shade: Double

    static let light = DrawerGlassLook(rim: 0.90, glow: 0.55, sheen: 0.22, shade: 0.08)
    static let dark = DrawerGlassLook(rim: 0.80, glow: 0.24, sheen: 0.10, shade: 0.10)

    static func look(for scheme: ColorScheme) -> DrawerGlassLook {
        scheme == .dark ? .dark : .light
    }
}

/// The light that is put over the glass of the drawer, to make the sheet read as a pane of thick
/// glass (ADR-047, "the highlights").
///
/// The system draws the glass, and the glass has an edge of its own, but it is a faint one: over
/// a light window the sheet is a pale veil, and over a dark one it is a dull slab. Four layers,
/// from the bottom, are drawn in the shape of the sheet and nothing outside it:
///
/// - the shade: the lower half is a little darker, so that the sheet has a bottom;
/// - the sheen: the top is a little lighter, a reflection that is gone before the middle;
/// - the glow: a soft band of white just inside the edge, which is what makes the pane look
///   thick;
/// - the rim: a line of white a point wide on the edge itself.
///
/// The light comes from the top left, so the glow and the rim are strongest there, weakest around
/// the middle of the diagonal, and a little stronger again at the bottom right, where the edge of
/// a thick pane takes what comes through it. That is a light on an edge, not a border: it has no
/// one color and no one width, and it is gone along most of the sheet.
///
/// Nothing in it takes an event or is read by VoiceOver: it is under the strip and the card, in
/// a view that does neither (`DrawerGlassView`).
struct DrawerGlassHighlights: View {
    /// The corner radius of the sheet.
    let cornerRadius: CGFloat
    /// Whether to draw nothing: the person asked the system for less transparency, and the glass
    /// is a frosted sheet then, which light on its edge would only make glossy.
    var quiet = false

    @Environment(\.colorScheme) private var scheme

    /// How the rim and the glow fall off along the diagonal, from the top left (0) to the bottom
    /// right (1): their strength there, as a fraction of their peak.
    private static let rimFalloff: [(location: CGFloat, strength: Double)] = [
        (0, 1), (0.30, 0.18), (0.62, 0.07), (1, 0.52),
    ]
    private static let glowFalloff: [(location: CGFloat, strength: Double)] = [
        (0, 1), (0.40, 0.30), (0.62, 0.15), (1, 0.60),
    ]

    /// Where the sheen and the shade begin and end, down the sheet from the top (0) to the
    /// bottom (1): the sheen is over the top 55 %, the shade over the lower 45 %.
    private static let middle: CGFloat = 0.55

    /// The width of the rim, and of the band of the glow and how soft its inner side is.
    private static let rimWidth: CGFloat = 1
    private static let glowWidth: CGFloat = 6
    private static let glowBlur: CGFloat = 3

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        if quiet {
            Color.clear
        } else {
            layers(DrawerGlassLook.look(for: scheme))
        }
    }

    private func layers(_ look: DrawerGlassLook) -> some View {
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(look.shade)],
                    startPoint: UnitPoint(x: 0.5, y: Self.middle), endPoint: .bottom))
            shape.fill(
                LinearGradient(
                    colors: [.white.opacity(look.sheen), .white.opacity(0)],
                    startPoint: .top, endPoint: UnitPoint(x: 0.5, y: Self.middle)))
            shape.strokeBorder(
                Self.diagonal(look.glow, Self.glowFalloff), lineWidth: Self.glowWidth
            )
            .blur(radius: Self.glowBlur)
            // The blur goes out over the edge too, and the sheet ends at its edge.
            .clipShape(shape)
            shape.strokeBorder(
                Self.diagonal(look.rim, Self.rimFalloff), lineWidth: Self.rimWidth)
        }
    }

    private static func diagonal(
        _ peak: Double, _ falloff: [(location: CGFloat, strength: Double)]
    ) -> LinearGradient {
        LinearGradient(
            stops: falloff.map {
                Gradient.Stop(color: .white.opacity(peak * $0.strength), location: $0.location)
            },
            startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Previews

/// A stand-in for the glass, which the canvas draws only for the whole drawer: a frosted pane
/// over a desktop, with the highlights on it.
private struct HighlightsOnAPane: View {
    var size = CGSize(width: 600, height: 167)
    var quiet = false

    var body: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(.regularMaterial)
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
