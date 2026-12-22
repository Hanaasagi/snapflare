import Foundation
import Testing

@testable import SnapFlare

@Suite("PinText")
struct PinTextTests {
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")

    @Test("the pin button of the thumbnail says what it does, in both languages")
    func pinButtonHelp() {
        #expect(PinText.pinButtonHelp(locale: Self.english) == "Pin to Screen")
        #expect(PinText.pinButtonHelp(locale: Self.chinese) == "固定到屏幕")
    }

    @Test("the buttons of a pin say what they do, in both languages")
    func pinHelp() {
        #expect(PinText.unpinHelp(locale: Self.english) == "Unpin")
        #expect(PinText.unpinHelp(locale: Self.chinese) == "取消固定")
        #expect(
            PinText.dragOutHelp(locale: Self.english)
                == "Drag into another app. The pin stays here.")
        #expect(PinText.dragOutHelp(locale: Self.chinese) == "拖进别的应用，固定的图留在这里")
    }

    @Test("the menu of a pin has four items, in both languages")
    func menu() {
        #expect(PinText.copyTitle(locale: Self.english) == "Copy")
        #expect(PinText.actualSizeTitle(locale: Self.english) == "Actual Size")
        #expect(PinText.unpinTitle(locale: Self.english) == "Unpin")
        #expect(PinText.copyTitle(locale: Self.chinese) == "复制")
        #expect(PinText.actualSizeTitle(locale: Self.chinese) == "实际大小")
        #expect(PinText.unpinTitle(locale: Self.chinese) == "取消固定")
    }

    @Test("the last item of the menu says how many pins it unpins")
    func unpinAllTitle() {
        #expect(PinText.unpinAllTitle(count: 3, locale: Self.english) == "Unpin All (3)")
        #expect(PinText.unpinAllTitle(count: 12, locale: Self.chinese) == "取消全部固定（12）")
    }

    @Test("a language without a translation gets English")
    func unknownLanguageGetsEnglish() {
        #expect(PinText.unpinTitle(locale: Locale(identifier: "ja")) == "Unpin")
    }
}
