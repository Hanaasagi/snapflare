import Testing

@testable import SnapFlare

/// The sizes a text can be set in (F-005, M3.2b): eight, from 12 to 96 points, the way a font
/// size menu offers them. They are a choice of their own and not the three widths of a line.
@Suite("TextSize")
struct TextSizeTests {
    @Test("a text is set in 12, 16, 24, 36, 48, 60, 72 or 96 points, the smallest first")
    func sizes() {
        #expect(TextSize.allCases == [.pt12, .pt16, .pt24, .pt36, .pt48, .pt60, .pt72, .pt96])
        #expect(TextSize.allCases.map(\.rawValue) == [12, 16, 24, 36, 48, 60, 72, 96])
        #expect(TextSize.allCases.map(\.points) == [12, 16, 24, 36, 48, 60, 72, 96])
    }

    @Test("a new text is 24 points, and so is the style that nothing has changed")
    func standard() {
        #expect(TextSize.standard == .pt24)
        #expect(AnnotationStyle().textSize == .pt24)
    }

    @Test("line width, text size, step diameter and band width apply to distinct kinds")
    func whichKindHasWhich() {
        for kind in AnnotationKind.allCases {
            #expect(kind.usesTextSize == (kind == .text), "\(kind)")
            #expect(kind.usesStepSize == (kind == .step), "\(kind)")
            #expect(kind.usesHighlightWidth == (kind == .highlight), "\(kind)")
            // Boxes have no line width. Text, step markers and highlighters each have their
            // own size.
            let usesWidth =
                ![AnnotationKind.text, .region, .spotlight, .step, .highlight].contains(kind)
            #expect(kind.usesWidth == usesWidth, "\(kind)")
        }
    }

    @Test("the size of a text does not change the width of a line, and the other way round")
    func independent() {
        var style = AnnotationStyle()
        style.textSize = .pt96
        #expect(style.width == .medium)
        style = AnnotationStyle()
        style.width = .thick
        #expect(style.textSize == .pt24)
        #expect(AnnotationStyle(textSize: .pt12) != AnnotationStyle())
    }
}
