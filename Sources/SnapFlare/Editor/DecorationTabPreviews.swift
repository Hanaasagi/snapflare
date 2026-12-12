import SwiftUI

/// What stands for the canvas behind the tab and the panel: a picture on its gray.
private struct CanvasBehind: View {
    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            Image(decorative: PreviewEditor.wallpaper(width: 756, height: 600), scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 6, y: 2)
                .padding(24)
        }
    }
}

/// The tab alone, as it is while the panel is away, in its three states, each on the canvas.
private struct TabStates: View {
    var body: some View {
        HStack(alignment: .top, spacing: 36) {
            labelled("Not decorated", decorated: false, kept: false)
            labelled("Decorated", decorated: true, kept: false)
            labelled("Kept out", decorated: true, kept: true)
        }
        .padding(24)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private func labelled(_ title: String, decorated: Bool, kept: Bool) -> some View {
        VStack(spacing: 10) {
            DecorationTab(
                state: PreviewEditor.state(decorated: decorated), isKept: kept, onPress: {})
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

#Preview("Decoration tab: not decorated, decorated, kept") {
    TabStates()
}

#Preview("Decoration tab: dark") {
    TabStates().preferredColorScheme(.dark)
}

/// The right of the editor window with the panel out. It lies over the canvas while the pointer
/// brings it out, and has a column of its own while a click on the tab keeps it.
private struct SlideOut: View {
    let decorated: Bool
    let kept: Bool

    var body: some View {
        let state = PreviewEditor.state(
            decorated: decorated, panel: true,
            wallpaper: .ready(PreviewEditor.wallpaper(width: 756, height: 204)))
        ZStack(alignment: .trailing) {
            CanvasBehind()
                .padding(.trailing, kept ? EditorGeometry.decorationPanelWidth : 0)
            HStack(spacing: 0) {
                DecorationTab(state: state, isKept: kept, onPress: {})
                DecorationPanel(state: state)
                    .frame(width: EditorGeometry.decorationPanelWidth)
            }
        }
        .frame(width: 640, height: 560)
    }
}

#Preview("Slide-out panel: over the canvas") {
    SlideOut(decorated: true, kept: false)
}

#Preview("Slide-out panel: over the canvas, dark") {
    SlideOut(decorated: true, kept: false)
        .preferredColorScheme(.dark)
}

#Preview("Slide-out panel: over the canvas, Simplified Chinese") {
    SlideOut(decorated: true, kept: false)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Slide-out panel: kept, a column beside the canvas") {
    SlideOut(decorated: true, kept: true)
}

#Preview("Slide-out panel: kept, dark") {
    SlideOut(decorated: true, kept: true)
        .preferredColorScheme(.dark)
}

#Preview("Slide-out panel: the decoration off") {
    SlideOut(decorated: false, kept: false)
}
