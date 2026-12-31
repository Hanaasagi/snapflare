import AppKit
import SwiftUI

/// The card of the watermark tool (M11.9, F-023): the words, the color, the opacity and the
/// density, left to right, as the other tools' cards are a row of their own. It is the same card
/// shell (`AttributeLayerCard`), the same capsule slider (`BlockSlider`) and the same palette
/// (`ColorSwatch`) the editor already has; there is no custom color. The field shows what the user
/// typed as they typed it, up to 16 characters; the picture renders the stripped text.
struct WatermarkCard: View {
    @ObservedObject var state: EditorState
    @Environment(\.locale) private var locale
    /// Flashes the field's own border when a keystroke or a paste went past the cap, as desktop
    /// clients do: the text stays at the cap and the border says why it stopped. There is no
    /// counter and no second rectangle stacked on the field.
    @State private var overLimit = false
    @State private var flashTask: Task<Void, Never>?

    var body: some View {
        HStack(spacing: 12) {
            field
            Divider().frame(height: 18)
            colors
            Divider().frame(height: 18)
            BlockSlider(
                value: state.watermark.opacity,
                scale: .percent(range: WatermarkSettings.opacityRange),
                name: "editor.attr.opacity",
                onBegin: { state.beginAdjusting() },
                onChange: { state.setWatermarkOpacity($0) },
                onEnd: { state.endAdjusting() })
            Divider().frame(height: 18)
            DensityLever(
                selected: state.watermark.density,
                begin: { state.beginWatermarkDensityDrag() },
                preview: { state.previewWatermarkDensity($0) },
                end: { state.endWatermarkDensityDrag() },
                choose: { state.setWatermarkDensity($0) })
        }
        .disabled(state.isBusy)
    }

    private func flash() {
        flashTask?.cancel()
        overLimit = true
        flashTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            overLimit = false
        }
    }

    /// One border, drawn here: the field itself is borderless, so the shape and the over-limit
    /// flash are the same control, not a rectangle stacked on the system bezel.
    private var field: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.07))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(
                    overLimit ? Color.red : Color.primary.opacity(0.18),
                    lineWidth: overLimit ? 1.5 : 1)
            WatermarkTextField(state: state, locale: locale, onReject: { flash() })
                .padding(.horizontal, 8)
        }
        .frame(width: 160, height: 24)
    }

    private var colors: some View {
        HStack(spacing: 2) {
            ForEach(AnnotationColor.allCases, id: \.self) { color in
                ColorSwatch(color: color, isSelected: color == state.watermark.color) {
                    state.setWatermarkColor(color)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("editor.attr.color", bundle: .snapflare))
    }
}

/// The words' field: a real borderless `NSTextField` inside the card's own rounded shape, so the
/// 16-character cap is enforced where the typing happens (a SwiftUI binding that truncates does
/// not stop the field editor), and ⌘Z / ⌘A / the arrow keys are the field's own while it has the
/// keyboard. The border and its over-limit flash belong to the shape around it, not to a second
/// rectangle stacked on a system bezel.
private struct WatermarkTextField: NSViewRepresentable {
    @ObservedObject var state: EditorState
    let locale: Locale
    var onReject: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state, onReject: onReject)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        field.stringValue = state.watermark.text
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
        // The card comes up with the keyboard in the field, as the other tools' cards come up
        // ready to use; the panel takes the keyboard only while the watermark tool is on.
        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        field.isEnabled = context.environment.isEnabled
        field.placeholderString = placeholder
        if !context.coordinator.isEditing, field.stringValue != state.watermark.text {
            field.stringValue = state.watermark.text
        }
    }

    private var placeholder: String {
        RecentsText.string("editor.watermark.placeholder", locale: locale)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let state: EditorState
        let onReject: () -> Void
        var isEditing = false

        init(state: EditorState, onReject: @escaping () -> Void) {
            self.state = state
            self.onReject = onReject
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            isEditing = true
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            // While an input method is composing, the marked text is not the words yet: leave it
            // alone, or a composition longer than the cap would be cut mid-word.
            if (field.currentEditor() as? NSTextView)?.hasMarkedText() == true { return }
            let limited = String(field.stringValue.prefix(WatermarkSettings.textLimit))
            if limited != field.stringValue {
                field.stringValue = limited
                onReject()
            }
            state.watermarkTextLive(limited)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            isEditing = false
            state.endWatermarkText()
        }
    }
}

/// The two-stop density lever (M11.9 acceptance): sparse or dense, as the smart mosaic's lever
/// has stops. A click or a drag chooses; a whole drag is one step of the history.
private struct DensityLever: View {
    let selected: WatermarkDensity
    let begin: () -> Void
    let preview: (WatermarkDensity) -> Void
    let end: () -> Void
    let choose: (WatermarkDensity) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var dragStartX: CGFloat?

    private let height: CGFloat = 28

    private func name(_ density: WatermarkDensity) -> String {
        RecentsText.string("editor.watermark.density.\(density.rawValue)", locale: locale)
    }

    private func nameWidth(_ density: WatermarkDensity) -> CGFloat {
        NSAttributedString(
            string: name(density),
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]
        ).size().width
    }

    /// A segment is wide enough for the knob (the longer word plus its grips) plus a breath, so
    /// the raised knob never covers the neighbour's name — in English "Sparse" is much wider
    /// than "疏", and a fixed width let the knob eat the "D" of "Dense".
    private var segment: CGFloat {
        max(48, (WatermarkDensity.allCases.map { nameWidth($0) }.max() ?? 0) + 35)
    }

    private var width: CGFloat { segment * 2 }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.07))
            HStack(spacing: 0) {
                ForEach(WatermarkDensity.allCases, id: \.self) { density in
                    Button {
                        choose(density)
                    } label: {
                        Text(verbatim: name(density))
                            .font(
                                .system(
                                    size: 12, weight: selected == density ? .semibold : .regular)
                            )
                            .foregroundStyle(
                                selected == density ? Color.accentColor : Color.primary
                            )
                            .frame(width: segment, height: height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected == density ? .isSelected : [])
                }
            }
            knob
        }
        .frame(width: width, height: height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("editor.attr.density", bundle: .snapflare))
        .accessibilityValue(Text(verbatim: name(selected)))
        .accessibilityAdjustableAction { direction in
            let all = WatermarkDensity.allCases
            let index = all.firstIndex(of: selected) ?? 0
            let next =
                direction == .increment
                ? min(index + 1, all.count - 1) : max(index - 1, 0)
            choose(all[next])
        }
    }

    /// The three hairlines at the ends of the knob, exactly as the smart mosaic's lever has
    /// them: they say the knob is a thing to take hold of.
    private var grip: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 1.5, height: 10)
            }
        }
    }

    private var knob: some View {
        let index = WatermarkDensity.allCases.firstIndex(of: selected) ?? 0
        let center = (CGFloat(index) + 0.5) * segment
        // The knob fits its word, so English is not cut and the neighbour's name is not covered.
        let textWidth = NSAttributedString(
            string: name(selected),
            attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]
        ).size().width
        let knobWidth = max(segment + 6, ceil(textWidth) + 29)
        return Capsule()
            .fill(Color(nsColor: colorScheme == .dark ? .controlBackgroundColor : .white))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.16), radius: 3, y: 1)
            .overlay(Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 1))
            .frame(width: knobWidth, height: 24)
            .overlay {
                HStack(spacing: 3) {
                    grip
                    Text(verbatim: name(selected))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    grip
                }
            }
            .offset(x: center - knobWidth / 2)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        if dragStartX == nil {
                            dragStartX = center
                            begin()
                        }
                        let x = (dragStartX ?? center) + value.translation.width
                        let index = min(
                            max(Int(x / segment), 0), WatermarkDensity.allCases.count - 1)
                        preview(WatermarkDensity.allCases[index])
                    }
                    .onEnded { _ in
                        dragStartX = nil
                        end()
                    })
    }
}

// MARK: Previews

private struct Gallery: View {
    let state: EditorState
    var body: some View {
        AttributeLayerCard(state: state, edge: .above, caretX: 80)
            .padding(24)
            .background(.bar)
    }
}

@MainActor private func previewState(
    text: String, opacity: Int, color: AnnotationColor, density: WatermarkDensity = .sparse
) -> EditorState {
    let state = EditorState(imageSize: CGSize(width: 800, height: 600))
    state.selectTool(.watermark)
    state.watermarkTextLive(text)
    state.endWatermarkText()
    state.setWatermarkOpacity(opacity)
    state.setWatermarkColor(color)
    state.setWatermarkDensity(density)
    return state
}

#Preview("Watermark card: empty, light") {
    Gallery(state: previewState(text: "", opacity: 20, color: .red))
}

#Preview("Watermark card: words, light") {
    Gallery(state: previewState(text: "仅供内部使用", opacity: 20, color: .black))
}

#Preview("Watermark card: words, dark") {
    Gallery(state: previewState(text: "INTERNAL ONLY", opacity: 45, color: .white))
        .preferredColorScheme(.dark)
}

#Preview("Watermark card: dense, dark") {
    Gallery(state: previewState(text: "Confidential", opacity: 100, color: .blue, density: .dense))
        .preferredColorScheme(.dark)
}

#Preview("Watermark card: Simplified Chinese") {
    Gallery(state: previewState(text: "仅供内部使用", opacity: 20, color: .black))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Watermark card: English, dense") {
    Gallery(state: previewState(text: "INTERNAL", opacity: 35, color: .purple, density: .dense))
        .environment(\.locale, Locale(identifier: "en"))
}
