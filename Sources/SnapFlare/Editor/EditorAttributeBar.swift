import SwiftUI

/// The attribute bar of the editor window (F-005): the look of what is selected, or of the tool
/// when nothing is, or of the text that is being typed, as much of it as the kind has: the color,
/// the line width and the fill; for a mosaic the effect, the strength and the width of the brush;
/// for a text the size and the background. With the select tool and nothing selected it is a line
/// of advice instead.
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
            case .controls(let kind, let style):
                if kind.usesEffect {
                    effects(selected: style.effect)
                    strengths(selected: style.strength)
                    Divider().frame(height: 18)
                }
                if kind.usesColor {
                    colors(selected: style.color)
                    Divider().frame(height: 18)
                }
                if kind == .text {
                    sizes(selected: style.width)
                } else {
                    widths(
                        selected: style.width,
                        label: kind == .mosaic ? "editor.attr.brush" : "editor.attr.width")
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

    /// The size of a text: a menu that shows the size in points, the way a font panel does.
    private func sizes(selected: AnnotationWidth) -> some View {
        HStack(spacing: 8) {
            Text("editor.attr.size", bundle: .snapflare)
                .foregroundStyle(.secondary)
                .fixedSize()
            SizeMenu(selected: selected) { state.setWidth($0) }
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

/// The size of a text as a menu of point sizes (16pt, 24pt, 36pt). The numbers are fixed Western
/// digits, like the date in a file name: they do not follow the language.
private struct SizeMenu: View {
    let selected: AnnotationWidth
    let choose: (AnnotationWidth) -> Void

    var body: some View {
        Menu {
            ForEach(AnnotationWidth.allCases, id: \.self) { width in
                Button {
                    choose(width)
                } label: {
                    if width == selected {
                        Label {
                            Text(verbatim: pointLabel(width))
                        } icon: {
                            Image(systemName: "checkmark")
                        }
                    } else {
                        Text(verbatim: pointLabel(width))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: "T")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                // Reserve the width of the widest size, so choosing one never moves the bar.
                ZStack(alignment: .leading) {
                    Text(verbatim: pointLabel(.thick))
                        .monospacedDigit()
                        .hidden()
                    Text(verbatim: pointLabel(selected))
                        .monospacedDigit()
                }
                Image(systemName: "chevron.up.chevron.down")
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
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(Text("editor.attr.size", bundle: .snapflare))
        .accessibilityLabel(Text("editor.attr.size", bundle: .snapflare))
        .accessibilityValue(Text(verbatim: pointLabel(selected)))
    }

    private func pointLabel(_ width: AnnotationWidth) -> String {
        "\(Int(width.points(for: .text)))pt"
    }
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

#Preview("Attribute bar: text, each of the three sizes") {
    VStack(spacing: 0) {
        ForEach(AnnotationWidth.allCases, id: \.self) { size in
            EditorAttributeBar(state: previewState(textSize: size))
        }
    }
    .frame(width: 600)
}

#Preview("Attribute bar: text, large, blue on a background, dark") {
    let state = PreviewEditor.state(tool: .text)
    state.setColor(.blue)
    state.setWidth(.thick)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 600)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: a text selected on the canvas") {
    let text = PreviewEditor.words(
        "Look here", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .orange, width: .thick, isFilled: true))
    return EditorAttributeBar(
        state: PreviewEditor.state(strokes: [text], select: CGPoint(x: 140, y: 110))
    )
    .frame(width: 600)
}

#Preview("Attribute bar: a text being typed, Simplified Chinese") {
    let text = PreviewEditor.words(
        "看这里", at: CGPoint(x: 120, y: 90),
        style: AnnotationStyle(color: .green, width: .medium, isFilled: true))
    return EditorAttributeBar(state: PreviewEditor.state(dragging: text))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: text, Simplified Chinese, dark") {
    EditorAttributeBar(state: previewState(textSize: .thick))
        .frame(width: 600)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

@MainActor
private func previewState(textSize size: AnnotationWidth) -> EditorState {
    let state = PreviewEditor.state(tool: .text)
    state.setWidth(size)
    return state
}
