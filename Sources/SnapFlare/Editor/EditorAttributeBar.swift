import SwiftUI

/// The groups of controls that the card of the attributes has, in the order they are drawn (M10.8).
/// The card puts a divider between a group and the next, and none at its ends, the same way for
/// every kind: the color and the width are two groups, and so are the effect of a mosaic and its
/// strength.
enum AttributeGroup: Hashable, Sendable {
    /// The two effects of a mosaic, as two pictures.
    /// Which shaft and head an arrow is drawn with (M11.12). Only an arrow has it, last, where
    /// the fill of a shape is.
    case arrowStyle
    case effect
    /// How strong the mosaic is, as a block to drag.
    case strength
    case color
    /// The width of a line, as three lines.
    case width
    /// The brush of a mosaic, as three dots.
    case brush
    /// The size of a text, as a menu.
    case textSize
    /// How dark the picture is outside the spotlights, as a block to drag.
    case dim
    /// The inside of a rectangle or an ellipse: hollow, or solid.
    case fill
    /// The background of a text: plain, boxed or a callout.
    case background
    /// The diameter of a step marker, as three growing dots (M12.3): the same three widths a
    /// line has, read as the size of the circle.
    case stepSize
    /// How wide the band of a highlighter is, as a block to drag that counts in points (M12.7).
    case highlightWidth
    /// The digit of the selected step marker, with − and + to renumber it (M12.3). Only a
    /// selected marker has it; the tool itself counts up on its own.
    case stepNumber
}

extension AnnotationKind {
    /// What the card has for this kind, left to right. A kind that has nothing to set has none.
    var attributeGroups: [AttributeGroup] {
        var groups: [AttributeGroup] = []
        if usesEffect { groups += [.effect, .strength] }
        if usesColor { groups.append(.color) }
        if usesTextSize {
            groups.append(.textSize)
        } else if usesWidth {
            groups.append(self == .mosaic ? .brush : .width)
        }
        // The diameter of a step marker, a block slider that counts in points (M12.3).
        if usesStepSize { groups.append(.stepSize) }
        // The width of a highlighter's band, the same capsule counting in points (M12.7).
        if usesHighlightWidth { groups.append(.highlightWidth) }
        if usesDim { groups.append(.dim) }
        // Only a rectangle or an ellipse has an inside, and a text has its background.
        if canFill { groups.append(.fill) }
        if hasBackground { groups.append(.background) }
        // The style of an arrow is last, where the fill of a shape is: the two pictures that say
        // which of the two it is (M11.12, 2026-12-30).
        if usesArrowStyle { groups.append(.arrowStyle) }
        return groups
    }
}

/// The attributes in one row (F-005, M10.4): the look of what is selected, or of the tool when
/// nothing is, or of the text that is being typed, as much of it as the kind has: the color, the
/// line width and the fill; for a mosaic the effect, the strength and the width of the brush; for a
/// text the size and the background; for a spotlight the dim, and nothing else. A tool that has
/// nothing to set, the crop tool among them, has no row.
///
/// The row has no word on it (M10.8): a color is a color, a width is three lines, a fill is a
/// hollow and a solid shape, and a strength is a block with a number. The name of each control is
/// its tooltip and what VoiceOver says, so the row is as wide in one language as in another.
///
/// The row is what `AttributeLayerCard` holds: the card above the bar, out of the window, has
/// this and its own look, and no more. With the select tool and nothing selected there is no layer
/// and the row has nothing.
struct EditorAttributeBar: View {
    @ObservedObject var state: EditorState

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            switch state.attributes {
            case .nothing, .smartMosaic, .watermark:
                EmptyView()
            case .controls(let kind, let style):
                let groups =
                    kind.attributeGroups
                    + (kind == .step && state.selectedAnnotation != nil
                        ? [AttributeGroup.stepNumber] : [])
                ForEach(groups.indices, id: \.self) { index in
                    if index > 0 { Divider().frame(height: 18) }
                    controls(of: groups[index], kind: kind, style: style)
                }
            }
        }
        .disabled(state.isBusy)
    }

    /// The controls of one group. A test measures them one by one, to see that the dividers are
    /// all there is between them.
    @ViewBuilder
    func controls(of group: AttributeGroup, kind: AnnotationKind, style: AnnotationStyle)
        -> some View
    {
        switch group {
        case .arrowStyle: arrowStyles(selected: style.arrowStyle)
        case .effect: effects(selected: style.effect)
        case .strength: strengths(selected: style.strength)
        case .color: colors(selected: style.color, palette: kind.palette)
        case .width: widths(selected: style.width, brush: false)
        case .brush: widths(selected: style.width, brush: true)
        case .textSize: sizes(selected: style.textSize)
        case .dim: dims(selected: style.dim)
        case .fill: fills(kind: kind, isFilled: style.isFilled, group: "editor.attr.fill")
        case .background:
            IconChoice(
                values: TextBackground.allCases, selected: style.textBackground,
                label: "editor.attr.background", icon: Self.backgroundIcon,
                name: { $0.nameKey }, choose: state.setTextBackground)
        case .stepSize: stepSizes(selected: style.stepSize)
        case .highlightWidth: highlightWidths(selected: style.highlightWidth)
        case .stepNumber: stepNumber(state.selectedAnnotation?.number ?? 1)
        }
    }

    private func colors(selected: AnnotationColor, palette: [AnnotationColor]) -> some View {
        HStack(spacing: 2) {
            ForEach(palette, id: \.self) { color in
                ColorSwatch(color: color, isSelected: color == selected) {
                    state.setColor(color)
                }
            }
        }
        .named("editor.attr.color")
    }

    /// The two styles of an arrow, as two pictures of an arrow (M11.12): a line with a triangle,
    /// and a band with a head whose back is cut in. No word, as the rest of the card.
    private func arrowStyles(selected: ArrowStyle) -> some View {
        IconChoice(
            values: ArrowStyle.allCases, selected: selected, label: "editor.attr.arrowStyle",
            icon: { Self.arrowStyleIcon($0) }, name: { "editor.arrowStyle.\($0.rawValue)" },
            choose: { state.setArrowStyle($0) })
    }

    /// The picture of a style of an arrow.
    static func arrowStyleIcon(_ style: ArrowStyle) -> EditorIcon {
        switch style {
        case .stroked: .arrowStroked
        case .tapered: .arrowTapered
        }
    }

    /// The two ways to make a mosaic, as two pictures: blocks, and a square whose edge fades. The
    /// group has no text of its own, only the names of its buttons: the tooltip and VoiceOver say
    /// what each is.
    private func effects(selected: MosaicEffect) -> some View {
        IconChoice(
            values: MosaicEffect.allCases, selected: selected, label: "editor.attr.effect",
            icon: { Self.effectIcon($0) }, name: { "editor.effect.\($0.rawValue)" },
            choose: { state.setEffect($0) })
    }

    /// The picture of an effect: blocks for the pixelate effect, a feathered square for the blur.
    static func effectIcon(_ effect: MosaicEffect) -> EditorIcon {
        switch effect {
        case .pixelate: .pixelate
        case .blur: .blur
        }
    }

    /// How strong the mosaic is, as a block to drag with the number in it (M10.8). The name of the
    /// setting is its tooltip and what VoiceOver says; the card writes no word for it.
    private func strengths(selected: MosaicStrength) -> some View {
        BlockSlider(
            value: selected.percent, scale: .percent(range: MosaicStrength.range),
            name: "editor.attr.strength",
            onBegin: { state.beginAdjusting() },
            onChange: { state.setStrength(MosaicStrength(percent: $0)) },
            onEnd: { state.endAdjusting() })
    }

    /// How dark the picture is outside the spotlights, as a block to drag with the number in it
    /// and the picture of the dim at its left end (M10.8). It is the only thing a spotlight has
    /// to set, and the picture says what it is, so the card writes no word for it.
    private func dims(selected: SpotlightDim) -> some View {
        BlockSlider(
            value: selected.percent, scale: .percent(range: SpotlightDim.range),
            name: "editor.attr.dim",
            width: BlockSlider.dimWidth, icon: .dim, onBegin: { state.beginAdjusting() },
            onChange: { state.setDim(SpotlightDim(percent: $0)) },
            onEnd: { state.endAdjusting() })
    }

    /// The size of a text: a menu that shows the size in points, the way a font panel does.
    private func sizes(selected: TextSize) -> some View {
        SizeMenu(selected: selected) { state.setTextSize($0) }
    }

    /// The width of a line, which is three lines of that thickness, or the brush of a mosaic,
    /// which is three dots of that size: the same three buttons.
    private func widths(selected: AnnotationWidth, brush: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(AnnotationWidth.allCases, id: \.self) { width in
                let shape: WidthButton.Shape = brush ? .dot : .line
                WidthButton(width: width, shape: shape, isSelected: width == selected) {
                    state.setWidth(width)
                }
            }
        }
        .named(brush ? "editor.attr.brush" : "editor.attr.width")
    }

    /// The diameter of a step marker as a block slider that counts in points (M12.3), the same
    /// capsule as the dim of a spotlight and the strength of a mosaic, but its number is a size
    /// rather than a percent. A whole drag is one step of the history.
    private func stepSizes(selected: StepSize) -> some View {
        BlockSlider(
            value: selected.points, scale: .points(range: StepSize.range),
            name: "editor.attr.stepSize",
            onBegin: { state.beginAdjusting() },
            onChange: { state.setStepSize(StepSize(points: $0)) },
            onEnd: { state.endAdjusting() })
    }

    /// How wide the band of a highlighter is (M12.7): the same capsule as the size of a step
    /// marker, counting in points, because a band is meant to cover one line of writing and
    /// lines are as tall as their writing is. A whole drag is one step of the history.
    private func highlightWidths(selected: HighlightWidth) -> some View {
        BlockSlider(
            value: selected.points, scale: .points(range: HighlightWidth.range),
            name: "editor.attr.highlightWidth",
            onBegin: { state.beginAdjusting() },
            onChange: { state.setHighlightWidth(HighlightWidth(points: $0)) },
            onEnd: { state.endAdjusting() })
    }

    /// The digit of the selected step marker, with − and + to renumber it (M12.3). Wordless as
    /// the rest of the card; − is dim at 1. The number is fixed Western digits, monospaced so the
    /// group does not change width as it counts.
    private func stepNumber(_ number: Int) -> some View {
        HStack(spacing: 2) {
            stepButton("minus", isEnabled: number > 1) { state.setStepNumber(number - 1) }
            Text("\(number)")
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: 20)
                .accessibilityHidden(true)
            stepButton("plus", isEnabled: true) { state.setStepNumber(number + 1) }
        }
        .named("editor.attr.stepNumber")
    }

    private func stepButton(
        _ symbol: String, isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        let name = key("editor.attr.stepNumber.\(symbol)")
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: false, isQuiet: true))
        .disabled(!isEnabled)
        .hoverTip(RecentsText.string("editor.attr.stepNumber.\(symbol)", locale: locale))
        .accessibilityLabel(Text(name, bundle: .snapflare))
    }

    static func backgroundIcon(_ background: TextBackground) -> EditorIcon {
        switch background {
        case .none: .tool(.text)
        case .solid: .boxedText
        case .callout: .calloutText
        }
    }

    /// The outline of a shape and its solid partner.
    private func fills(kind: AnnotationKind, isFilled: Bool, group: LocalizedStringKey)
        -> some View
    {
        IconChoice(
            values: [false, true], selected: isFilled, label: group,
            icon: { Self.fillIcon(kind: kind, isFilled: $0) },
            name: { Self.fillName(isFilled: $0) },
            choose: { state.setFilled($0) })
    }

    /// The picture of the fill that is on or off: the tool's own, and its solid partner.
    static func fillIcon(kind: AnnotationKind, isFilled: Bool) -> EditorIcon {
        switch kind {
        case .ellipse: isFilled ? .solidEllipse : .tool(.ellipse)
        default: isFilled ? .solidRectangle : .tool(.rectangle)
        }
    }

    /// The key of the name that the tooltip and VoiceOver give the fill that is on or off.
    static func fillName(isFilled: Bool) -> String {
        return isFilled ? "editor.fill.solid" : "editor.fill.hollow"
    }
}

extension View {
    /// What VoiceOver says when it enters a group of controls that has no word of its own on the
    /// card: the group is one place, with the buttons inside it.
    fileprivate func named(_ label: LocalizedStringKey) -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel(Text(label, bundle: .snapflare))
    }
}

/// A key of the catalog that is made at run time, such as `editor.color.red`. It has to be made
/// from a `String`: `LocalizedStringKey("editor.color.\(name)")` makes it a format string,
/// `editor.color.%@`, which no catalog has, and what is shown is the key itself.
private func key(_ name: String) -> LocalizedStringKey {
    LocalizedStringKey(name)
}

/// A few pictures of which one is on, for a choice between two or three things that a picture
/// says better than a word: the two effects of a mosaic, a shape hollow or solid, a text with and
/// without a box (M10.8). They are drawn as the three widths are, with nothing around them: the
/// one that is on is in the accent color on its tint, and the others are gray. A box behind the
/// group would be one more block of gray in a row that is meant to be light, and a segmented
/// control of the system takes about 145 points for each segment, whatever is on it, where the
/// bar has 600. The name of each picture is its tooltip and what VoiceOver says, and the group has
/// the name of what it sets.
private struct IconChoice<Value: Hashable>: View {
    let values: [Value]
    let selected: Value
    /// What the whole group is for, as a key of the catalog: what VoiceOver says on entering it.
    let label: LocalizedStringKey
    let icon: (Value) -> EditorIcon
    /// The key of the name of each button.
    let name: (Value) -> String
    let choose: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                BarButton(
                    icon: icon(value), title: name(value), isSelected: value == selected,
                    isQuiet: true
                ) {
                    choose(value)
                }
            }
        }
        .named(label)
    }
}

/// One color of the palette. The picture is the color; VoiceOver and the tooltip say its name.
struct ColorSwatch: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        let name = key("editor.color.\(color.rawValue)")
        Button(action: action) {
            Circle()
                .fill(
                    Color(.sRGB, red: color.rgb.red, green: color.rgb.green, blue: color.rgb.blue)
                )
                // A thin edge, so that white shows on a light bar and black on a dark one.
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.3), lineWidth: 0.5))
                .frame(width: 16, height: 16)
                .padding(3)
                .overlay(
                    Circle().strokeBorder(Color.accentColor, lineWidth: 2).opacity(
                        isSelected ? 1 : 0)
                )
        }
        .buttonStyle(.plain)
        .hoverTip(RecentsText.string("editor.color.\(color.rawValue)", locale: locale))
        .accessibilityLabel(Text(name, bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The size of a text as a pill that says the size, `36pt`, and opens a menu of the eight sizes
/// with a tick at the one that is on. The numbers are fixed Western digits, like the date in a
/// file name: they do not follow the language.
///
/// The pill is drawn here and the list is the system's menu. A menu keeps the keyboard where it
/// is, so the words being typed stay as they are while the size is chosen; a popover would be a
/// window of its own that takes the keyboard from the text. The label of a `Menu` has to be a
/// button's for the system to leave it as it is drawn: with the default style it keeps only one
/// picture and one line of text, and draws its own arrow after them.
private struct SizeMenu: View {
    let selected: TextSize
    let choose: (TextSize) -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        Menu {
            Picker(
                selection: Binding(get: { selected }, set: { choose($0) }),
                content: {
                    ForEach(TextSize.allCases, id: \.self) { size in
                        Text(verbatim: size.menuTitle).tag(size)
                    }
                },
                label: { Text("editor.attr.size", bundle: .snapflare) }
            )
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            pill
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(BarButtonStyle(isSelected: false))
        .fixedSize()
        .hoverTip(RecentsText.string("editor.attr.size", locale: locale))
        .accessibilityLabel(Text("editor.attr.size", bundle: .snapflare))
        .accessibilityValue(Text(verbatim: selected.menuTitle))
    }

    /// The size and an arrow in a thin frame, as high as the buttons of the bar.
    private var pill: some View {
        HStack(spacing: 4) {
            // As wide as the widest size, so that choosing one never moves the bar.
            ZStack(alignment: .leading) {
                Text(verbatim: TextSize.pt96.menuTitle)
                    .hidden()
                Text(verbatim: selected.menuTitle)
            }
            .monospacedDigit()
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 24)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
        )
    }
}

extension TextBackground {
    var nameKey: String { "editor.background.\(rawValue)" }
}

extension TextSize {
    /// The size as the menu and the pill say it: `36pt`.
    fileprivate var menuTitle: String { "\(rawValue)pt" }
}

/// One of the three widths, drawn as a short line of that thickness, or, for the brush of a
/// mosaic, as a dot of that size: the brush is a round stamp, and a line says less about it. A
/// line or a dot is a solid shape, and in the color of the text it would be a heavy blot on the
/// card: it is gray, and in the accent color when it is the one that is on.
struct WidthButton: View {
    enum Shape {
        case line
        case dot
    }

    let width: AnnotationWidth
    let shape: Shape
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        let name = key("editor.width.\(width.rawValue)")
        Button(action: action) {
            picture
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: isSelected, isQuiet: true))
        .hoverTip(RecentsText.string("editor.width.\(width.rawValue)", locale: locale))
        .accessibilityLabel(Text(name, bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var picture: some View {
        switch shape {
        case .line: Capsule().frame(width: 16, height: thickness)
        case .dot: Circle().frame(width: diameter, height: diameter)
        }
    }

    /// Not the width of the line itself, which would be too thick to draw in a button.
    private var thickness: CGFloat {
        switch width {
        case .thin: 1.5
        case .medium: 3
        case .thick: 6
        }
    }

    /// The three dots grow by about the same step each, up to the height of the button.
    private var diameter: CGFloat {
        switch width {
        case .thin: 5
        case .medium: 9
        case .thick: 14
        }
    }
}

#Preview("Attribute layer: arrow") {
    AttributeLayerCard(state: PreviewEditor.state())
        .frame(width: 600)
}

#Preview("Attribute layer: rectangle, filled, blue") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.blue)
    state.setFilled(true)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
}

#Preview("Attribute layer: ellipse selected on the canvas") {
    AttributeLayerCard(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, select: CGPoint(x: 580, y: 360))
    )
    .frame(width: 600)
}

#Preview("Attribute layer: each of the three widths") {
    VStack(spacing: 10) {
        ForEach(AnnotationWidth.allCases, id: \.self) { width in
            AttributeLayerCard(state: previewState(width: width))
        }
    }
    .frame(width: 600)
}

@MainActor
private func previewState(width: AnnotationWidth) -> EditorState {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setWidth(width)
    return state
}

#Preview("Attribute layer: dark, black selected") {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setColor(.black)
    state.setWidth(.thick)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: dark, white selected") {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setColor(.white)
    state.setWidth(.thin)
    state.setFilled(true)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: Simplified Chinese") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.orange)
    state.setFilled(true)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: highlighter") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .highlight))
        .frame(width: 600)
}

#Preview("Attribute layer: highlighter, wide and green, dark") {
    let state = PreviewEditor.state(tool: .highlight)
    state.setColor(.green)
    state.setHighlightWidth(.large)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: highlighter, Simplified Chinese") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .highlight))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: pen") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .pen))
        .frame(width: 600)
}

#Preview("Attribute layer: pen, thick and purple, dark") {
    let state = PreviewEditor.state(tool: .pen)
    state.setColor(.purple)
    state.setWidth(.thick)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: a pen line selected on the canvas") {
    let line = PreviewEditor.Stroke(
        tool: .pen, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 300, y: 110),
        through: [CGPoint(x: 160, y: 60), CGPoint(x: 210, y: 110), CGPoint(x: 260, y: 70)],
        style: AnnotationStyle(color: .orange, width: .thin))
    return AttributeLayerCard(
        state: PreviewEditor.state(strokes: [line], select: CGPoint(x: 120, y: 90))
    )
    .frame(width: 600)
}

#Preview("Attribute layer: mosaic, the effects and the strengths") {
    VStack(spacing: 10) {
        ForEach(MosaicEffect.allCases, id: \.self) { effect in
            ForEach([25, 50, 80, 100], id: \.self) { percent in
                AttributeLayerCard(
                    state: previewState(effect: effect, strength: MosaicStrength(percent: percent))
                )
            }
        }
    }
    .frame(width: 600)
}

#Preview("Attribute layer: mosaic, each of the three brushes") {
    VStack(spacing: 10) {
        ForEach(AnnotationWidth.allCases, id: \.self) { width in
            AttributeLayerCard(state: previewState(effect: .pixelate, width: width))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute layer: a mosaic selected on the canvas") {
    let mosaic = PreviewEditor.Stroke(
        tool: .mosaic, from: CGPoint(x: 150, y: 250), to: CGPoint(x: 650, y: 250),
        style: AnnotationStyle(width: .thick, effect: .blur, strength: .strong))
    return AttributeLayerCard(
        state: PreviewEditor.state(strokes: [mosaic], select: CGPoint(x: 400, y: 250))
    )
    .frame(width: 600)
}

#Preview("Attribute layer: mosaic, dark") {
    AttributeLayerCard(state: previewState(effect: .blur, strength: .weak))
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: pen, Simplified Chinese") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .pen))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: mosaic, Simplified Chinese") {
    AttributeLayerCard(state: previewState(effect: .blur, strength: .strong))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: mosaic, Simplified Chinese, dark") {
    AttributeLayerCard(state: previewState(effect: .pixelate, strength: .medium))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

@MainActor
private func previewState(
    effect: MosaicEffect, strength: MosaicStrength = .medium, width: AnnotationWidth = .medium
) -> EditorState {
    let state = PreviewEditor.state(tool: .mosaic)
    state.setEffect(effect)
    state.setStrength(strength)
    state.setWidth(width)
    return state
}

#Preview("Attribute layer: text") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .text))
        .frame(width: 600)
}

#Preview("Attribute layer: text, each of the eight sizes") {
    VStack(spacing: 10) {
        ForEach(TextSize.allCases, id: \.self) { size in
            AttributeLayerCard(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute layer: text, each of the eight sizes, dark") {
    VStack(spacing: 10) {
        ForEach(TextSize.allCases, id: \.self) { size in
            AttributeLayerCard(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Attribute layer: text, 96 points, blue on a background, dark") {
    let state = PreviewEditor.state(tool: .text)
    state.setColor(.blue)
    state.setTextSize(.pt96)
    state.setTextBackground(.solid)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: a text selected on the canvas") {
    let text = PreviewEditor.words(
        "Look here", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .orange, textSize: .pt36, textBackground: .solid))
    return AttributeLayerCard(
        state: PreviewEditor.state(strokes: [text], select: CGPoint(x: 140, y: 110))
    )
    .frame(width: 600)
}

#Preview("Attribute layer: a text being typed, Simplified Chinese") {
    let text = PreviewEditor.words(
        "看这里", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .green, textSize: .pt24, textBackground: .solid))
    return AttributeLayerCard(state: PreviewEditor.state(dragging: text))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: text, Simplified Chinese, dark") {
    AttributeLayerCard(state: previewState(textSize: .pt48))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: text, Simplified Chinese, each of the eight sizes") {
    VStack(spacing: 10) {
        ForEach(TextSize.allCases, id: \.self) { size in
            AttributeLayerCard(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

@MainActor
private func previewState(textSize size: TextSize) -> EditorState {
    let state = PreviewEditor.state(tool: .text)
    state.setTextSize(size)
    return state
}

// MARK: Previews of the line and the spotlight

@MainActor
private func previewState(dim: SpotlightDim) -> EditorState {
    let state = PreviewEditor.state(tool: .spotlight)
    state.setDim(dim)
    return state
}

#Preview("Attribute layer: line") {
    let state = PreviewEditor.state(tool: .line)
    state.setColor(.blue)
    state.setWidth(.thick)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
}

#Preview("Attribute layer: spotlight, from the lightest dim to the darkest") {
    VStack(spacing: 10) {
        ForEach([10, 35, 55, 75, 90], id: \.self) { percent in
            AttributeLayerCard(state: previewState(dim: SpotlightDim(percent: percent)))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute layer: spotlight, from the lightest dim to the darkest, dark") {
    VStack(spacing: 10) {
        ForEach([10, 35, 55, 75, 90], id: \.self) { percent in
            AttributeLayerCard(state: previewState(dim: SpotlightDim(percent: percent)))
        }
    }
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Attribute layer: spotlight, Simplified Chinese") {
    VStack(spacing: 10) {
        ForEach([10, 35, 55, 75, 90], id: \.self) { percent in
            AttributeLayerCard(state: previewState(dim: SpotlightDim(percent: percent)))
        }
    }
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute layer: ellipse, hollow and solid") {
    VStack(spacing: 10) {
        ForEach([false, true], id: \.self) { filled in
            let state = PreviewEditor.state(tool: .ellipse)
            let _ = state.setFilled(filled)
            AttributeLayerCard(state: state)
        }
    }
    .frame(width: 600)
}

@MainActor
private var textBackgroundChoices: some View {
    VStack(spacing: 10) {
        ForEach(TextBackground.allCases, id: \.self) { background in
            let state = PreviewEditor.state(tool: .text)
            let _ = state.setTextBackground(background)
            AttributeLayerCard(state: state)
        }
    }
    .frame(width: 600)
}

#Preview("Text backgrounds") { textBackgroundChoices }
#Preview("Text backgrounds, dark") { textBackgroundChoices.preferredColorScheme(.dark) }

#Preview("Attribute layer: a region of the automatic mosaic has no brush") {
    AttributeLayerCard(
        state: PreviewEditor.state(
            autoRegions: [PreviewEditor.sampleRegions[0]], select: CGPoint(x: 200, y: 71))
    )
    .frame(width: 600)
}

// MARK: Previews of the two places of the card

/// The card is above the bar of the editor window, with its tip down on the tool, and under the
/// bar of the editing in place, with its tip up on the tool (`AttributeLayerGeometry` chooses).
/// Each of the three has the tip on the edge that the place gives it, so that a preview of the
/// card says which way the tip goes in each of them.
#Preview("Attribute layer: mosaic and spotlight under the bar, the tip up") {
    VStack(spacing: 10) {
        AttributeLayerCard(state: previewState(effect: .blur), edge: .below)
        AttributeLayerCard(state: previewState(dim: SpotlightDim(percent: 35)), edge: .below)
        AttributeLayerCard(state: PreviewEditor.state(tool: .text), edge: .below)
    }
    .frame(width: 600)
}

#Preview("Attribute layer: a spotlight selected on the canvas") {
    let spotlight = PreviewEditor.Stroke(
        tool: .spotlight, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 400, y: 200),
        style: AnnotationStyle(dim: .strong))
    return AttributeLayerCard(
        state: PreviewEditor.state(strokes: [spotlight], select: CGPoint(x: 120, y: 140))
    )
    .frame(width: 600)
}

#Preview("Attribute layer: a line selected on the canvas, Simplified Chinese, dark") {
    let line = PreviewEditor.Stroke(
        tool: .line, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 400, y: 200),
        style: AnnotationStyle(color: .orange, width: .thin))
    return AttributeLayerCard(
        state: PreviewEditor.state(strokes: [line], select: CGPoint(x: 260, y: 145))
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
    .preferredColorScheme(.dark)
}

#Preview("Attribute layer: arrow, the tapered style chosen") {
    let state = PreviewEditor.state()
    state.setArrowStyle(.tapered)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
}

#Preview("Attribute layer: arrow, tapered, dark") {
    let state = PreviewEditor.state()
    state.setArrowStyle(.tapered)
    state.setColor(.yellow)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: arrow, tapered, Simplified Chinese") {
    let state = PreviewEditor.state()
    state.setArrowStyle(.tapered)
    return AttributeLayerCard(state: state)
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

// MARK: Step counter (M12.3)

#Preview("Attribute layer: step tool") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .step))
        .frame(width: 600)
}

#Preview("Attribute layer: step marker selected (number 3)") {
    AttributeLayerCard(state: PreviewEditor.state(strokes: PreviewEditor.steps, tool: .step))
        .frame(width: 600)
}

#Preview("Attribute layer: step marker selected (number 1, minus dim)") {
    AttributeLayerCard(
        state: PreviewEditor.state(strokes: [PreviewEditor.steps[0]], tool: .step)
    )
    .frame(width: 600)
}

#Preview("Attribute layer: step marker selected, dark") {
    AttributeLayerCard(state: PreviewEditor.state(strokes: PreviewEditor.steps, tool: .step))
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute layer: step tool, Simplified Chinese") {
    AttributeLayerCard(state: PreviewEditor.state(tool: .step))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
