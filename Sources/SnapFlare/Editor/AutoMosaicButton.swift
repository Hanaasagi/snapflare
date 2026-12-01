import SwiftUI

/// The button of the automatic mosaic on the main bar (F-103): a picture and, when the window has
/// room, words that say what a tap does. It draws what the state says and nothing else; what the
/// state is and what a tap does are in `AutoMosaic`.
///
/// With regions on, the button looks pressed, as the one that is on in a row of tools does. With
/// the words it is as wide as its widest state, the one with regions on, so that nothing on the
/// bar moves when the state changes.
struct AutoMosaicButton: View {
    let state: AutoMosaic.ButtonState
    /// Whether the words are on the button, or only the picture. The bar decides, by the room.
    let showsWords: Bool
    let action: () -> Void

    @Environment(\.locale) private var locale

    private var isOn: Bool {
        if case .hasRegions = state { return true }
        return false
    }

    var body: some View {
        Button(action: action) {
            if showsWords {
                // The state with the most words, and the longest number, is laid out under the
                // one that is shown: it gives the width.
                ZStack {
                    content(for: .hasRegions(AutoMosaic.ButtonState.badgeLimit + 1), drawn: false)
                        .hidden()
                    content(for: state, drawn: true)
                }
            } else {
                picture(for: state)
                    .frame(width: 28, height: 24)
            }
        }
        .buttonStyle(BarButtonStyle(isSelected: isOn))
        .help(Text(AutoMosaicText.buttonHelp(for: state, locale: locale)))
        .accessibilityLabel(Text(AutoMosaicText.buttonTitle(for: state, locale: locale)))
        .accessibilityHint(Text(AutoMosaicText.buttonHelp(for: state, locale: locale)))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The picture and the words of a state; with `drawn` false only the room they take.
    private func content(for state: AutoMosaic.ButtonState, drawn: Bool) -> some View {
        HStack(spacing: 5) {
            Group {
                if drawn { picture(for: state) } else { Color.clear }
            }
            .frame(width: 16, height: 16)
            Text(AutoMosaicText.buttonTitle(for: state, locale: locale))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 24)
    }

    @ViewBuilder
    private func picture(for state: AutoMosaic.ButtonState) -> some View {
        switch state {
        case .idle: Image(systemName: "wand.and.stars")
        case .detecting: ProgressView().controlSize(.small)
        case .hasRegions: Image(systemName: "wand.and.stars.inverse")
        }
    }
}

// MARK: Previews

private struct Gallery: View {
    let words: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AutoMosaicButton(state: .idle, showsWords: words, action: {})
            AutoMosaicButton(state: .detecting, showsWords: words, action: {})
            AutoMosaicButton(state: .hasRegions(5), showsWords: words, action: {})
            AutoMosaicButton(state: .hasRegions(150), showsWords: words, action: {})
        }
        .padding(16)
        .background(.bar)
    }
}

#Preview("Auto mosaic button: the words, in each state") {
    Gallery(words: true)
}

#Preview("Auto mosaic button: the picture only, in each state") {
    Gallery(words: false)
}

#Preview("Auto mosaic button: the words, dark") {
    Gallery(words: true)
        .preferredColorScheme(.dark)
}

#Preview("Auto mosaic button: the picture only, dark") {
    Gallery(words: false)
        .preferredColorScheme(.dark)
}

#Preview("Auto mosaic button: the words, Simplified Chinese") {
    Gallery(words: true)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Auto mosaic button: the words, Simplified Chinese, dark") {
    Gallery(words: true)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
        .preferredColorScheme(.dark)
}
