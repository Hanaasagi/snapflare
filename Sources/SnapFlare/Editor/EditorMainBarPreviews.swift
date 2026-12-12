import SwiftUI

/// The main bar of the editor with each of the ten tools on, one bar under the other, at the
/// width of the narrowest window: the picture of every tool on its button, and the bar as tight
/// as it gets.
private struct EveryTool: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(EditorTool.allCases, id: \.self) { tool in
                let state = PreviewEditor.state(strokes: PreviewEditor.sample, tool: tool)
                EditorMainBar(
                    state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
            }
        }
        .frame(width: EditorGeometry.minimumContentSize.width)
    }
}

#Preview("Main bar: each of the ten tools on") {
    EveryTool()
}

#Preview("Main bar: each of the ten tools on, dark") {
    EveryTool()
        .preferredColorScheme(.dark)
}

#Preview("Main bar: each of the ten tools on, Simplified Chinese") {
    EveryTool()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Main bar: each of the ten tools on, Simplified Chinese, dark") {
    EveryTool()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}

/// The main bar with the panel of the decoration closed, then open: the button of the decoration
/// is on in the second.
private struct DecorationButtonStates: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach([false, true], id: \.self) { open in
                let state = PreviewEditor.state(
                    strokes: PreviewEditor.sample, decorated: open, panel: open)
                EditorMainBar(
                    state: state, auto: PreviewEditor.auto(for: state), onSave: {}, onCopy: {})
            }
        }
        .frame(width: EditorGeometry.minimumContentSize.width)
    }
}

#Preview("Main bar: the decoration button, the panel closed and open") {
    DecorationButtonStates()
}

#Preview("Main bar: the decoration button, dark") {
    DecorationButtonStates()
        .preferredColorScheme(.dark)
}

#Preview("Main bar: the decoration button, Simplified Chinese") {
    DecorationButtonStates()
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
