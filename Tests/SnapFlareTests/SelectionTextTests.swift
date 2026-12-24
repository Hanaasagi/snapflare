import CoreGraphics
import Foundation
import Testing

@testable import SnapFlare

@Suite("SelectionText")
struct SelectionTextTests {
    private let english = Locale(identifier: "en")
    private let chinese = Locale(identifier: "zh-Hans")

    @Test("the size label is the width and the height with a multiplication sign")
    func sizeLabel() {
        #expect(SelectionText.sizeLabel(width: 640, height: 480, locale: english) == "640 × 480")
        #expect(SelectionText.sizeLabel(width: 640, height: 480, locale: chinese) == "640 × 480")
    }

    @Test("a size in points is rounded to whole numbers, half up")
    func sizeLabelRounds() {
        #expect(
            SelectionText.sizeLabel(for: CGSize(width: 300.5, height: 200.4), locale: english)
                == "301 × 200")
        #expect(
            SelectionText.sizeLabel(for: CGSize(width: 0.5, height: 1.49), locale: english)
                == "1 × 1")
    }

    @Test("the window label puts the app name in front of the size")
    func windowLabel() {
        let size = CGSize(width: 1186, height: 527)

        #expect(
            SelectionText.windowLabel(app: "Finder", size: size, locale: english)
                == "Finder · 1186 × 527")
        #expect(
            SelectionText.windowLabel(app: "访达", size: size, locale: chinese) == "访达 · 1186 × 527")
    }

    @Test("a long app name is cut in the middle so that the label stays short")
    func longAppNameIsShortened() {
        let name = String(repeating: "abcdefghij", count: 4)

        let label = SelectionText.windowLabel(
            app: name, size: CGSize(width: 100, height: 50), locale: english)

        #expect(label == "abcdefghijab…jabcdefghij · 100 × 50")
        #expect(SelectionText.shortened("Safari") == "Safari")
        #expect(SelectionText.shortened(String(repeating: "x", count: 24)).count == 24)
        #expect(SelectionText.shortened(String(repeating: "x", count: 25)).count == 24)
        #expect(SelectionText.shortened(String(repeating: "x", count: 25)).contains("…"))
    }

    @Test("the magnifier ratio label is localized only for free")
    func ratioLabel() {
        #expect(SelectionText.ratioLabel(.free, locale: english) == "Free")
        #expect(SelectionText.ratioLabel(.free, locale: chinese) == "自由")
        #expect(SelectionText.ratioLabel(.square, locale: english) == "1:1")
        #expect(SelectionText.ratioLabel(.r4x3, locale: chinese) == "4:3")
        #expect(SelectionText.ratioLabel(.r16x9, locale: english) == "16:9")
        #expect(SelectionText.ratioLabel(.r9x16, locale: chinese) == "9:16")
    }

    @Test("the hint of a scrolling capture names it and says what to drag over")
    func scrollHint() {
        #expect(
            SelectionText.scrollHint(locale: english)
                == SelectionText.Hint(
                    title: "Scrolling capture",
                    detail: "Drag over the part of the page that scrolls"))
        #expect(
            SelectionText.scrollHint(locale: chinese)
                == SelectionText.Hint(title: "滚动截图", detail: "拖动框选页面中需要滚动的部分"))
    }
}
