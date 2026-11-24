import SwiftUI

/// The attribute bar of the editor window (F-005): the color, the line width and the fill of what
/// is selected, or of the tool when nothing is. With the select tool and nothing selected it is a
/// line of advice instead.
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
                colors(selected: style.color)
                Divider().frame(height: 18)
                widths(selected: style.width)
                // Only a rectangle or an ellipse has an inside.
                if kind != .arrow {
                    Divider().frame(height: 18)
                    Toggle(
                        isOn: Binding(get: { style.isFilled }, set: { state.setFilled($0) })
                    ) {
                        Text("editor.attr.fill", bundle: .snapflare)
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
            HStack(spacing: 2) {
                ForEach(AnnotationColor.allCases, id: \.self) { color in
                    Swatch(color: color, isSelected: color == selected) {
                        state.setColor(color)
                    }
                }
            }
        }
    }

    private func widths(selected: AnnotationWidth) -> some View {
        HStack(spacing: 8) {
            Text("editor.attr.width", bundle: .snapflare)
                .foregroundStyle(.secondary)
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

/// One color of the palette. The picture is the color; VoiceOver and the tooltip say its name.
private struct Swatch: View {
    let color: AnnotationColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let name = LocalizedStringKey("editor.color.\(color.rawValue)")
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

/// One of the three widths, drawn as a short line of that thickness.
private struct WidthButton: View {
    let width: AnnotationWidth
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let name = LocalizedStringKey("editor.width.\(width.rawValue)")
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
        .frame(width: 560)
}

#Preview("Attribute bar: rectangle, filled, blue") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.blue)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 560)
}

#Preview("Attribute bar: ellipse selected on the canvas") {
    EditorAttributeBar(
        state: PreviewEditor.state(strokes: PreviewEditor.sample, select: CGPoint(x: 580, y: 360))
    )
    .frame(width: 560)
}

#Preview("Attribute bar: select tool, nothing selected") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 560)
}

#Preview("Attribute bar: each of the three widths") {
    VStack(spacing: 0) {
        ForEach(AnnotationWidth.allCases, id: \.self) { width in
            EditorAttributeBar(state: previewState(width: width))
        }
    }
    .frame(width: 560)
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
        .frame(width: 560)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: dark, white selected") {
    let state = PreviewEditor.state(tool: .ellipse)
    state.setColor(.white)
    state.setWidth(.thin)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 560)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: the hint, dark") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 560)
        .preferredColorScheme(.dark)
}

#Preview("Attribute bar: Simplified Chinese") {
    let state = PreviewEditor.state(tool: .rectangle)
    state.setColor(.orange)
    state.setFilled(true)
    return EditorAttributeBar(state: state)
        .frame(width: 560)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Attribute bar: the hint, Simplified Chinese") {
    EditorAttributeBar(state: PreviewEditor.state(tool: .select))
        .frame(width: 560)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
