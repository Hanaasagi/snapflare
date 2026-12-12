import SwiftUI

/// The attribute bar of the editor window (F-005): the look of what is selected, or of the tool
/// when nothing is, or of the text that is being typed, as much of it as the kind has: the color,
/// the line width and the fill; for a mosaic the effect, the strength and the width of the brush;
/// for a text the size and the background; for a spotlight the dim, and nothing else. With the
/// select tool and nothing selected it is a line of advice instead, and with the crop tool a line
/// that says how to crop.
///
/// The bar is always there and always of the same height, so the canvas never moves when it
/// changes.
struct EditorAttributeBar: View {
    @ObservedObject var state: EditorState

    var body: some View {
        HStack(spacing: 12) {
            switch state.attributes {
            case .hint:
                Text("editor.attr.hint", bundle: .snapflare)
                    .foregroundStyle(.secondary)
            case .cropHint:
                Text("editor.attr.crop", bundle: .snapflare)
                    .foregroundStyle(.secondary)
            case .controls(let kind, let style):
                if kind.usesEffect {
                    effects(selected: style.effect)
                    strengths(selected: style.strength)
                    // A mosaic has its brush after them; a region has nothing more.
                    if kind.usesWidth { Divider().frame(height: 18) }
                }
                if kind.usesColor {
                    colors(selected: style.color)
                    Divider().frame(height: 18)
                }
                if kind.usesTextSize {
                    sizes(selected: style.textSize)
                } else if kind.usesWidth {
                    widths(
                        selected: style.width,
                        label: kind == .mosaic ? "editor.attr.brush" : "editor.attr.width")
                }
                if kind.usesDim {
                    dims(selected: style.dim)
                }
                // Only a rectangle or an ellipse has an inside, and a text has its background.
                if kind.canFill || kind.hasBackground {
                    Divider().frame(height: 18)
                    Toggle(
                        isOn: Binding(get: { style.isFilled }, set: { state.setFilled($0) })
                    ) {
                        Text(
                            kind == .text ? "editor.attr.background" : "editor.attr.fill",
                            bundle: .snapflare)
                    }
                    .toggleStyle(.checkbox)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: EditorGeometry.attributeBarHeight)
        .disabled(state.isBusy)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func colors(selected: AnnotationColor) -> some View {
        HStack(spacing: 8) {
            Text("editor.attr.color", bundle: .snapflare)
                .foregroundStyle(.secondary)
                .fixedSize()
            HStack(spacing: 2) {
                ForEach(AnnotationColor.allCases, id: \.self) { color in
                    Swatch(color: color, isSelected: color == selected) {
                        state.setColor(color)
                    }
                }
            }
        }
    }

    /// The two ways to make a mosaic. The group has no text of its own, only the names of its
    /// buttons: the tooltip and VoiceOver say what it is for.
    private func effects(selected: MosaicEffect) -> some View {
        SegmentedChoice(
            values: MosaicEffect.allCases, selected: selected, label: "editor.attr.effect",
            name: { key("editor.effect.\($0.rawValue)") },
            choose: { state.setEffect($0) })
    }

    private func strengths(selected: MosaicStrength) -> some View {
        SegmentedChoice(
            values: MosaicStrength.allCases, selected: selected, label: "editor.attr.strength",
            name: { key("editor.strength.\($0.rawValue)") },
            choose: { state.setStrength($0) })
    }

    /// How dark the picture is outside the spotlights: the name of the setting, and its three
    /// steps. It is the only thing a spotlight has to set, so it has its name written out. The
    /// group does not say its name again to VoiceOver.
    private func dims(selected: SpotlightDim) -> some View {
        HStack(spacing: 8) {
            Text("editor.attr.dim", bundle: .snapflare)
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(true)
            SegmentedChoice(
                values: SpotlightDim.allCases, selected: selected, label: "editor.attr.dim",
                name: { key("editor.dim.\($0.rawValue)") },
                choose: { state.setDim($0) })
        }
    }

    /// The size of a text: a menu that shows the size in points, the way a font panel does.
    private func sizes(selected: TextSize) -> some View {
        HStack(spacing: 8) {
            Text("editor.attr.size", bundle: .snapflare)
                .foregroundStyle(.secondary)
                .fixedSize()
            SizeMenu(selected: selected) { state.setTextSize($0) }
        }
    }

    /// The width of a line, or the brush of a mosaic, which is the same three buttons.
    private func widths(selected: AnnotationWidth, label: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Text(label, bundle: .snapflare)
                .foregroundStyle(.secondary)
                .fixedSize()
            HStack(spacing: 2) {
                ForEach(AnnotationWidth.allCases, id: \.self) { width in
                    WidthButton(width: width, isSelected: width == selected) {
                        state.setWidth(width)
                    }
                }
            }
        }
    }
}

/// A key of the catalog that is made at run time, such as `editor.color.red`. It has to be made
/// from a `String`: `LocalizedStringKey("editor.color.\(name)")` makes it a format string,
/// `editor.color.%@`, which no catalog has, and what is shown is the key itself.
private func key(_ name: String) -> LocalizedStringKey {
    LocalizedStringKey(name)
}

/// A row of buttons of which one is on, for a choice from a few named things. It looks like a
/// segmented control, but is as wide as its words are: the system's control in a SwiftUI picker
/// takes about 145 points for each segment, whatever is written on it, and the bar has 600.
private struct SegmentedChoice<Value: Hashable>: View {
    let values: [Value]
    let selected: Value
    /// What the whole group is for, as a key of the catalog: the tooltip, and what VoiceOver says.
    let label: LocalizedStringKey
    let name: (Value) -> LocalizedStringKey
    let choose: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                Button {
                    choose(value)
                } label: {
                    Text(name(value), bundle: .snapflare)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 28, minHeight: 24)
                }
                .buttonStyle(BarButtonStyle(isSelected: value == selected))
                .accessibilityAddTraits(value == selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .help(Text(label, bundle: .snapflare))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(label, bundle: .snapflare))
    }
}

/// One color of the palette. The picture is the color; VoiceOver and the tooltip say its name.
private struct Swatch: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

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
        .help(Text(name, bundle: .snapflare))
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
        .help(Text("editor.attr.size", bundle: .snapflare))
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

extension TextSize {
    /// The size as the menu and the pill say it: `36pt`.
    fileprivate var menuTitle: String { "\(rawValue)pt" }
}

/// One of the three widths, drawn as a short line of that thickness.
private struct WidthButton: View {
    let width: AnnotationWidth
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let name = key("editor.width.\(width.rawValue)")
        Button(action: action) {
            Capsule()
                .frame(width: 16, height: thickness)
                .frame(width: 28, height: 24)
        }
        .buttonStyle(BarButtonStyle(isSelected: isSelected))
        .help(Text(name, bundle: .snapflare))
        .accessibilityLabel(Text(name, bundle: .snapflare))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Not the width of the line itself, which would be too thick to draw in a button.
    private var thickness: CGFloat {
        switch width {
        case .thin: 1.5
        case .medium: 3
        case .thick: 6
        }
    }
}

#Preview("Attribute bar: arrow") {
    EditorAttributeBar(state: PreviewEditor.state())
        .frame(width: 600)
}

#Preview("Attribute bar: rectangle, filled, blue") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.blue)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
}

#Preview("Attribute bar: ellipse selected on the canvas") {
    EditorAttributeBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, select: CGPoint(x: 580, y: 360))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: select tool, nothing selected") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 600)
}

#Preview("Attribute bar: each of the three widths") {
    VStack(spacing: 0) {
        ForEach(AnnotationWidth.allCases, id: \.self) { width in
            EditorAttributeBar(state: previewState(width: width))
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

#Preview("Attribute bar: dark, black selected") {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setColor(.black)
    state.setWidth(.thick)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: dark, white selected") {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setColor(.white)
    state.setWidth(.thin)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: the hint, dark") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: Simplified Chinese") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.orange)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: the hint, Simplified Chinese") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: crop") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .crop))
        .frame(width: EditorGeometry.minimumContentSize.width)
}

#Preview("Attribute bar: crop, dark") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .crop))
        .frame(width: EditorGeometry.minimumContentSize.width)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: crop, Simplified Chinese") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .crop))
        .frame(width: EditorGeometry.minimumContentSize.width)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: pen") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .pen))
        .frame(width: 600)
}

#Preview("Attribute bar: pen, thick and purple, dark") {
    let state = PreviewEditor.state(tool: .pen)
    state.setColor(.purple)
    state.setWidth(.thick)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: a pen line selected on the canvas") {
    let line = PreviewEditor.Stroke(
        tool: .pen, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 300, y: 110),
        through: [CGPoint(x: 160, y: 60), CGPoint(x: 210, y: 110), CGPoint(x: 260, y: 70)],
        style: AnnotationStyle(color: .orange, width: .thin))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [line], select: CGPoint(x: 120, y: 90))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: mosaic, the effects and the strengths") {
    VStack(spacing: 0) {
        ForEach(MosaicEffect.allCases, id: \.self) { effect in
            ForEach(MosaicStrength.allCases, id: \.self) { strength in
                EditorAttributeBar(state: previewState(effect: effect, strength: strength))
            }
        }
    }
    .frame(width: 600)
}

#Preview("Attribute bar: mosaic, each of the three brushes") {
    VStack(spacing: 0) {
        ForEach(AnnotationWidth.allCases, id: \.self) { width in
            EditorAttributeBar(state: previewState(effect: .pixelate, width: width))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute bar: a mosaic selected on the canvas") {
    let mosaic = PreviewEditor.Stroke(
        tool: .mosaic, from: CGPoint(x: 150, y: 250), to: CGPoint(x: 650, y: 250),
        style: AnnotationStyle(width: .thick, effect: .blur, strength: .strong))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [mosaic], select: CGPoint(x: 400, y: 250))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: mosaic, dark") {
    EditorAttributeBar(state: previewState(effect: .blur, strength: .weak))
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: pen, Simplified Chinese") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .pen))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: mosaic, Simplified Chinese") {
    EditorAttributeBar(state: previewState(effect: .blur, strength: .strong))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: mosaic, Simplified Chinese, dark") {
    EditorAttributeBar(state: previewState(effect: .pixelate, strength: .medium))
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

#Preview("Attribute bar: text") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .text))
        .frame(width: 600)
}

#Preview("Attribute bar: text, each of the eight sizes") {
    VStack(spacing: 0) {
        ForEach(TextSize.allCases, id: \.self) { size in
            EditorAttributeBar(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute bar: text, each of the eight sizes, dark") {
    VStack(spacing: 0) {
        ForEach(TextSize.allCases, id: \.self) { size in
            EditorAttributeBar(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Attribute bar: text, 96 points, blue on a background, dark") {
    let state = PreviewEditor.state(tool: .text)
    state.setColor(.blue)
    state.setTextSize(.pt96)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: a text selected on the canvas") {
    let text = PreviewEditor.words(
        "Look here", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .orange, textSize: .pt36, isFilled: true))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [text], select: CGPoint(x: 140, y: 110))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: a text being typed, Simplified Chinese") {
    let text = PreviewEditor.words(
        "看这里", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .green, textSize: .pt24, isFilled: true))
    return EditorAttributeBar(state: PreviewEditor.state(dragging: text))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: text, Simplified Chinese, dark") {
    EditorAttributeBar(state: previewState(textSize: .pt48))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: text, Simplified Chinese, each of the eight sizes") {
    VStack(spacing: 0) {
        ForEach(TextSize.allCases, id: \.self) { size in
            EditorAttributeBar(state: previewState(textSize: size))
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

#Preview("Attribute bar: line") {
    let state = PreviewEditor.state(tool: .line)
    state.setColor(.blue)
    state.setWidth(.thick)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
}

#Preview("Attribute bar: spotlight, each of the three dims") {
    VStack(spacing: 0) {
        ForEach(SpotlightDim.allCases, id: \.self) { dim in
            EditorAttributeBar(state: previewState(dim: dim))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute bar: spotlight, each of the three dims, dark") {
    VStack(spacing: 0) {
        ForEach(SpotlightDim.allCases, id: \.self) { dim in
            EditorAttributeBar(state: previewState(dim: dim))
        }
    }
    .frame(width: 600)
    .preferredColorScheme(.dark)
}

#Preview("Attribute bar: spotlight, Simplified Chinese") {
    VStack(spacing: 0) {
        ForEach(SpotlightDim.allCases, id: \.self) { dim in
            EditorAttributeBar(state: previewState(dim: dim))
        }
    }
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: a spotlight selected on the canvas") {
    let spotlight = PreviewEditor.Stroke(
        tool: .spotlight, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 400, y: 200),
        style: AnnotationStyle(dim: .strong))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [spotlight], select: CGPoint(x: 120, y: 140))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: a line selected on the canvas, Simplified Chinese, dark") {
    let line = PreviewEditor.Stroke(
        tool: .line, from: CGPoint(x: 120, y: 90), to: CGPoint(x: 400, y: 200),
        style: AnnotationStyle(color: .orange, width: .thin))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [line], select: CGPoint(x: 260, y: 145))
    )
    .frame(width: 600)
    .environment(\.locale, Locale(identifier: "zh-Hans"))
    .preferredColorScheme(.dark)
}
