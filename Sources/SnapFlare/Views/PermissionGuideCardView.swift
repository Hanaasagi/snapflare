import AppKit
import SwiftUI

/// What the card of the permission guide shows, kept by `PermissionGuideController` and drawn by
/// `PermissionGuideCardView`. The window of the card holds one view for as long as the guide
/// lasts, and this is what changes in it.
@MainActor
final class PermissionGuideCardState: ObservableObject {
    @Published var step: PermissionGuideModel.Step
    @Published var card: PermissionGuideText.Card
    /// Where the card is next to the window, which is where its tip points.
    @Published var placement: PermissionGuideGeometry.Placement
    /// Whether the card has appeared. It is false until the window is on screen, so that the fade
    /// in is seen, and stays true after that.
    @Published var isPresented = false

    /// The app that the icon in B drags, and its picture.
    let appURL: URL
    let icon: NSImage

    init(
        step: PermissionGuideModel.Step, card: PermissionGuideText.Card,
        placement: PermissionGuideGeometry.Placement = .below, appURL: URL, icon: NSImage
    ) {
        self.step = step
        self.card = card
        self.placement = placement
        self.appURL = appURL
        self.icon = icon
    }
}

/// What the user can do on the card. The controller supplies them.
struct PermissionGuideActions {
    var close: () -> Void = {}
    var notListed: () -> Void = {}
    var dragBegan: () -> Void = {}
    var dragEnded: () -> Void = {}
}

/// The outline of the card: a rounded rectangle with a small tip on the side that faces the
/// window of System Settings, so that it is clear whose card this is (F-017). The shape is given
/// the whole window of the card, and the tip is in the band that
/// `PermissionGuideGeometry.panelFrame` adds on that side.
struct GuideCardShape: Shape {
    /// The side of the card that has the tip, nil for none.
    var tip: Edge?
    var cornerRadius: CGFloat = 16
    var tipHeight: CGFloat = PermissionGuideGeometry.tipHeight
    var tipWidth: CGFloat = 16

    /// The side of the card on which the tip is for a card in `placement`.
    static func tipEdge(for placement: PermissionGuideGeometry.Placement) -> Edge? {
        switch placement {
        case .below: return .top
        case .right: return .leading
        case .left: return .trailing
        case .inside: return nil
        }
    }

    /// The card itself, without the band of the tip.
    func body(in rect: CGRect) -> CGRect {
        switch tip {
        case .top:
            return CGRect(
                x: rect.minX, y: rect.minY + tipHeight, width: rect.width,
                height: rect.height - tipHeight)
        case .bottom:
            return CGRect(
                x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - tipHeight)
        case .leading:
            return CGRect(
                x: rect.minX + tipHeight, y: rect.minY, width: rect.width - tipHeight,
                height: rect.height)
        case .trailing:
            return CGRect(
                x: rect.minX, y: rect.minY, width: rect.width - tipHeight, height: rect.height)
        case nil: return rect
        }
    }

    func path(in rect: CGRect) -> Path {
        let body = body(in: rect)
        let radius = min(cornerRadius, body.height / 2, body.width / 2)
        let halfTip = tipWidth / 2
        var path = Path()
        path.move(to: CGPoint(x: body.minX + radius, y: body.minY))
        // The top edge, left to right.
        if tip == .top {
            path.addLine(to: CGPoint(x: body.midX - halfTip, y: body.minY))
            path.addLine(to: CGPoint(x: body.midX, y: body.minY - tipHeight))
            path.addLine(to: CGPoint(x: body.midX + halfTip, y: body.minY))
        }
        path.addLine(to: CGPoint(x: body.maxX - radius, y: body.minY))
        path.addArc(
            tangent1End: CGPoint(x: body.maxX, y: body.minY),
            tangent2End: CGPoint(x: body.maxX, y: body.minY + radius), radius: radius)
        // The right edge, top to bottom.
        if tip == .trailing {
            path.addLine(to: CGPoint(x: body.maxX, y: body.midY - halfTip))
            path.addLine(to: CGPoint(x: body.maxX + tipHeight, y: body.midY))
            path.addLine(to: CGPoint(x: body.maxX, y: body.midY + halfTip))
        }
        path.addLine(to: CGPoint(x: body.maxX, y: body.maxY - radius))
        path.addArc(
            tangent1End: CGPoint(x: body.maxX, y: body.maxY),
            tangent2End: CGPoint(x: body.maxX - radius, y: body.maxY), radius: radius)
        // The bottom edge, right to left.
        if tip == .bottom {
            path.addLine(to: CGPoint(x: body.midX + halfTip, y: body.maxY))
            path.addLine(to: CGPoint(x: body.midX, y: body.maxY + tipHeight))
            path.addLine(to: CGPoint(x: body.midX - halfTip, y: body.maxY))
        }
        path.addLine(to: CGPoint(x: body.minX + radius, y: body.maxY))
        path.addArc(
            tangent1End: CGPoint(x: body.minX, y: body.maxY),
            tangent2End: CGPoint(x: body.minX, y: body.maxY - radius), radius: radius)
        // The left edge, bottom to top.
        if tip == .leading {
            path.addLine(to: CGPoint(x: body.minX, y: body.midY + halfTip))
            path.addLine(to: CGPoint(x: body.minX - tipHeight, y: body.midY))
            path.addLine(to: CGPoint(x: body.minX, y: body.midY - halfTip))
        }
        path.addLine(to: CGPoint(x: body.minX, y: body.minY + radius))
        path.addArc(
            tangent1End: CGPoint(x: body.minX, y: body.minY),
            tangent2End: CGPoint(x: body.minX + radius, y: body.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}

/// What is on the card, laid out at the width of the card and as high as it needs: the icon of the
/// app at the left, the same in every state, at its right the title, the sentence that says what
/// to do, and what the state needs, a line of where to look or a link, and at the right edge the
/// button that closes the card. The three are on one middle line, so the icon and the button are
/// in the middle of the card however many words there are. How high the card is depends on the
/// words, and `PermissionGuideCardMetrics` asks.
///
/// Every state is the same card: the icon is where the eye starts and says whose card it is, and
/// only the words change when the user goes from A to B or to C. In B the icon is the one that is
/// dragged into the list; in A and C it is only a picture.
struct PermissionGuideCardContent: View {
    /// The side of the icon, which is the side of the picture that follows the pointer in B.
    static let iconSide = GuideDragIconView.dragImageSide
    static let leadingPadding: CGFloat = 14
    /// Between the icon and the words. The icon has room of its own around the picture.
    static let iconSpacing: CGFloat = 10
    /// Between the words and the button that closes the card.
    static let closeSpacing: CGFloat = 6
    static let trailingPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 12

    let step: PermissionGuideModel.Step
    let card: PermissionGuideText.Card
    let appURL: URL
    let icon: NSImage
    var actions = PermissionGuideActions()

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            appIcon
                .padding(.trailing, Self.iconSpacing)
            VStack(alignment: .leading, spacing: 3) {
                Text(card.title)
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(card.body)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let fallback = card.fallback {
                    Text(fallback)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                }
                if let link = card.notListedLink {
                    GuideLink(title: link, action: actions.notListed)
                        .padding(.top, 5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            GuideCloseButton(label: card.closeLabel, action: actions.close)
                .padding(.leading, Self.closeSpacing)
        }
        .padding(.leading, Self.leadingPadding)
        .padding(.trailing, Self.trailingPadding)
        .padding(.vertical, Self.verticalPadding)
        .frame(width: PermissionGuideGeometry.cardWidth, alignment: .topLeading)
    }

    @ViewBuilder
    private var appIcon: some View {
        if step == .drag, let label = card.dragLabel {
            GuideDraggableIcon(
                appURL: appURL, icon: icon, label: label, actions: actions)
        } else {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: Self.iconSide, height: Self.iconSide)
                .accessibilityHidden(true)
        }
    }
}

// MARK: What the pointer does on the card

// The pointer itself does not change over any of these: the card belongs to an app that is not in
// front, System Settings is, and the system lets only the app in front change the pointer
// (ADR-017, ADR-023). What the card can do is look different while the pointer is over a thing
// that does something, and each of these does, so that the user can tell it from the words.

/// The look of a link: the color of a link, and an underline while the pointer is on it.
struct GuideLinkLabel: View {
    let title: String
    var isHovering = false

    var body: some View {
        Text(title)
            .font(.system(size: 12))
            .underline(isHovering)
            .foregroundStyle(Color.accentColor)
    }
}

/// A line of text that does something when it is clicked.
private struct GuideLink: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            GuideLinkLabel(title: title, isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .background(GuideHoverTracker { isHovering = $0 })
    }
}

/// The look of the button that closes the card: a cross, on a round plate while the pointer is on
/// it.
struct GuideCloseLabel: View {
    var isHovering = false

    var body: some View {
        Image(systemName: "xmark")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isHovering ? .primary : .secondary)
            .frame(width: 20, height: 20)
            .background(Circle().fill(Color.primary.opacity(isHovering ? 0.12 : 0)))
            .contentShape(Circle())
    }
}

private struct GuideCloseButton: View {
    let label: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            GuideCloseLabel(isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .background(GuideHoverTracker { isHovering = $0 })
    }
}

/// The icon that is dragged into the list in B, with a plate behind it while the pointer is on it,
/// as on a thing that can be picked up.
private struct GuideDraggableIcon: View {
    let appURL: URL
    let icon: NSImage
    let label: String
    let actions: PermissionGuideActions
    @State private var isHovering = false
    private let side = PermissionGuideCardContent.iconSide

    var body: some View {
        GuideDragIcon(
            appURL: appURL, icon: icon, label: label, onDragBegan: actions.dragBegan,
            onDragEnded: actions.dragEnded
        )
        .frame(width: side, height: side)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(isHovering ? 0.1 : 0))
                .padding(-3)
        }
        .background(GuideHoverTracker { isHovering = $0 })
    }
}

/// The card of the permission guide (F-017): `PermissionGuideCardContent` over the material that
/// the notice of F-015 has, with the tip on the side that faces the window. On macOS 26 and later
/// the material is glass, as the drawer has (ADR-047). It fills the window it is in, which is as
/// large as `PermissionGuideCardMetrics` and `PermissionGuideGeometry.panelFrame` say.
struct PermissionGuideCardView: View {
    @ObservedObject var state: PermissionGuideCardState
    var actions = PermissionGuideActions()

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the card is below its place when it starts to appear, in points.
    static let appearOffset: CGFloat = 8
    static let cornerRadius: CGFloat = 16

    private var shape: GuideCardShape {
        GuideCardShape(
            tip: GuideCardShape.tipEdge(for: state.placement), cornerRadius: Self.cornerRadius)
    }

    var body: some View {
        PermissionGuideCardContent(
            step: state.step, card: state.card, appURL: state.appURL, icon: state.icon,
            actions: actions
        )
        .padding(tipPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { GuideCardBackground(shape: shape) }
        .overlay {
            // A hairline that is dark on a light desktop and light on a dark one.
            shape.stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
        }
        .opacity(state.isPresented ? 1 : 0)
        .offset(y: state.isPresented || reduceMotion ? 0 : Self.appearOffset)
        .animation(.easeOut(duration: 0.25), value: state.isPresented)
        .accessibilityElement(children: .contain)
    }

    /// The card is inside the band that the tip is in.
    private var tipPadding: EdgeInsets {
        var insets = EdgeInsets()
        let band = PermissionGuideGeometry.tipHeight
        switch GuideCardShape.tipEdge(for: state.placement) {
        case .top: insets.top = band
        case .bottom: insets.bottom = band
        case .leading: insets.leading = band
        case .trailing: insets.trailing = band
        case nil: break
        }
        return insets
    }
}

/// The sheet behind the card: glass on macOS 26 and later, the material of the notice before.
private struct GuideCardBackground: View {
    let shape: GuideCardShape

    var body: some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.regularMaterial)
            }
        #else
            shape.fill(.regularMaterial)
        #endif
    }
}

/// How large the card is for what it says. The text decides: the same state is 99 points high in
/// Chinese and 128 in English on macOS 15 and later, and a fixed height would cut one of them or
/// leave the other empty.
@MainActor
enum PermissionGuideCardMetrics {
    /// The size of the card, without the band of its tip, for `card` in `step`: the width of
    /// every card, and the height its content wants.
    static func size(
        step: PermissionGuideModel.Step, card: PermissionGuideText.Card
    ) -> CGSize {
        let measuring = NSHostingView(
            rootView: PermissionGuideCardContent(
                step: step, card: card, appURL: URL(fileURLWithPath: "/"), icon: NSImage()))
        return CGSize(
            width: PermissionGuideGeometry.cardWidth, height: ceil(measuring.fittingSize.height))
    }
}

// MARK: Previews

/// A desktop-like ground, with a block that stands for the window of System Settings, so that the
/// card has something to take its color from and something to point at.
private struct GuidePreviewGround: View {
    let placement: PermissionGuideGeometry.Placement
    let content: AnyView

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.36, green: 0.52, blue: 0.78),
                    Color(red: 0.86, green: 0.62, blue: 0.52),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(white: 0.5).opacity(0.5))
                .frame(width: 360, height: 220)
                .offset(windowOffset)
            content.offset(cardOffset)
        }
        .frame(width: 900, height: 520)
    }

    private var windowOffset: CGSize {
        switch placement {
        case .below: return CGSize(width: 0, height: -80)
        case .right: return CGSize(width: -200, height: 0)
        case .left: return CGSize(width: 200, height: 0)
        case .inside: return .zero
        }
    }

    private var cardOffset: CGSize {
        switch placement {
        case .below: return CGSize(width: 0, height: 120)
        case .right: return CGSize(width: 200, height: -45)
        case .left: return CGSize(width: -200, height: -45)
        case .inside: return CGSize(width: 0, height: 80)
        }
    }
}

@MainActor
private func guidePreview(
    _ step: PermissionGuideModel.Step, version: PermissionGuideVersion, language: String,
    placement: PermissionGuideGeometry.Placement, scheme: ColorScheme
) -> some View {
    let card = PermissionGuideText.card(
        for: step, version: version, locale: Locale(identifier: language))
    let state = PermissionGuideCardState(
        step: step, card: card, placement: placement,
        appURL: Bundle.main.bundleURL, icon: NSApp?.applicationIconImage ?? NSImage())
    state.isPresented = true
    // The window of the card, as large as the controller makes it.
    let size = PermissionGuideGeometry.panelFrame(
        forCard: CGRect(
            origin: .zero, size: PermissionGuideCardMetrics.size(step: step, card: card)),
        placement: placement
    ).size
    return GuidePreviewGround(
        placement: placement,
        content: AnyView(
            PermissionGuideCardView(state: state).frame(width: size.width, height: size.height))
    )
    .environment(\.colorScheme, scheme)
}

private let previewModern = PermissionGuideVersion(majorVersion: 26, minorVersion: 6)
private let previewLegacy = PermissionGuideVersion(majorVersion: 14, minorVersion: 6)
private let previewAfterDrag = PermissionGuideVersion(majorVersion: 27, minorVersion: 3)

#Preview("A below: light, English") {
    guidePreview(.turnOn, version: previewModern, language: "en", placement: .below, scheme: .light)
}

#Preview("A below: dark, English") {
    guidePreview(.turnOn, version: previewModern, language: "en", placement: .below, scheme: .dark)
}

#Preview("A below: light, Chinese") {
    guidePreview(
        .turnOn, version: previewModern, language: "zh-Hans", placement: .below, scheme: .light)
}

#Preview("A below: dark, Chinese") {
    guidePreview(
        .turnOn, version: previewModern, language: "zh-Hans", placement: .below, scheme: .dark)
}

#Preview("A on macOS 14: legacy name") {
    guidePreview(.turnOn, version: previewLegacy, language: "en", placement: .below, scheme: .light)
}

#Preview("A on macOS 27.3: with the line for the link") {
    guidePreview(
        .turnOn, version: previewAfterDrag, language: "en", placement: .right, scheme: .light)
}

#Preview("B drag, right: light, English") {
    guidePreview(.drag, version: previewModern, language: "en", placement: .right, scheme: .light)
}

#Preview("B drag, right: dark, Chinese") {
    guidePreview(
        .drag, version: previewModern, language: "zh-Hans", placement: .right, scheme: .dark)
}

#Preview("C plus, left: light, English") {
    guidePreview(
        .clickPlus, version: previewAfterDrag, language: "en", placement: .left, scheme: .light)
}

/// What the close button and the link look like at rest, and with the pointer on them.
private struct GuideHoverSamples: View {
    var body: some View {
        HStack(spacing: 24) {
            GuideCloseLabel()
            GuideCloseLabel(isHovering: true)
            GuideLinkLabel(title: "SnapFlare isn’t in the list?")
            GuideLinkLabel(title: "SnapFlare isn’t in the list?", isHovering: true)
        }
        .padding(24)
        .background(.background)
    }
}

#Preview("Hover: the close button and the link, light") {
    GuideHoverSamples().environment(\.colorScheme, .light)
}

#Preview("Hover: the close button and the link, dark") {
    GuideHoverSamples().environment(\.colorScheme, .dark)
}
