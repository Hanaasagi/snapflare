import Foundation
import Testing

@testable import SnapFlare

/// The texts of the editor (F-005), written out here as the specification lists them and checked
/// against the compiled catalog in both languages. Writing them twice is the point: a typo in the
/// catalog, or a wording that drifts away from the specification, shows up as a difference.
@Suite("EditorStrings")
struct EditorStringsTests {
    private struct Row {
        let key: String
        let english: String
        let chinese: String
    }

    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh_Hans_CN")

    private func bundle(_ language: String) throws -> Bundle {
        let path = try #require(Bundle.snapflare.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }

    /// Every key of the table "文案" of F-005, except the one with a plural.
    private static let rows: [Row] = [
        Row(key: "editor.window.title", english: "Edit Screenshot", chinese: "编辑截图"),
        Row(key: "editor.tool.select", english: "Select", chinese: "选择"),
        Row(key: "editor.tool.arrow", english: "Arrow", chinese: "箭头"),
        Row(key: "editor.tool.line", english: "Line", chinese: "直线"),
        Row(key: "editor.tool.rectangle", english: "Rectangle", chinese: "矩形"),
        Row(key: "editor.tool.ellipse", english: "Ellipse", chinese: "椭圆"),
        Row(key: "editor.tool.pen", english: "Pen", chinese: "画笔"),
        Row(key: "editor.tool.spotlight", english: "Spotlight", chinese: "聚光灯"),
        Row(key: "editor.tool.text", english: "Text", chinese: "文字"),
        Row(key: "editor.tool.mosaic", english: "Mosaic", chinese: "马赛克"),
        Row(key: "editor.tool.crop", english: "Crop", chinese: "裁剪"),
        Row(key: "editor.action.undo", english: "Undo", chinese: "撤销"),
        Row(key: "editor.action.undo.help", english: "Undo (⌘Z)", chinese: "撤销（⌘Z）"),
        Row(key: "editor.action.redo", english: "Redo", chinese: "重做"),
        Row(key: "editor.action.redo.help", english: "Redo (⇧⌘Z)", chinese: "重做（⇧⌘Z）"),
        Row(key: "editor.action.copy", english: "Copy", chinese: "复制"),
        Row(
            key: "editor.action.copy.help",
            english: "Copy the image to the clipboard and close (⌘C with nothing selected)",
            chinese: "把图片复制到剪贴板并关闭（未选中标注时按 ⌘C）"),
        Row(key: "editor.action.save", english: "Save", chinese: "保存"),
        Row(
            key: "editor.action.save.help",
            english: "Save the image as a PNG file and close (⌘S)",
            chinese: "把图片保存为 PNG 文件并关闭（⌘S）"),
        Row(key: "editor.zoom.out", english: "Zoom Out", chinese: "缩小"),
        Row(key: "editor.zoom.in", english: "Zoom In", chinese: "放大"),
        Row(key: "editor.zoom.percent", english: "%lld%%", chinese: "%lld%%"),
        Row(
            key: "editor.zoom.toggle.help", english: "Switch between fit and 100%",
            chinese: "在“适应窗口”与 100% 之间切换"),
        Row(
            key: "editor.attr.hint", english: "Click an annotation to select it",
            chinese: "单击标注可选中它"),
        Row(
            key: "editor.attr.crop",
            english:
                "Drag on the picture to choose what to keep, then click ✓. Click ✕ to give up.",
            chinese: "在图上拖出要保留的区域，满意点 ✓，不要点 ✕。"),
        Row(key: "editor.crop.apply", english: "Apply", chinese: "应用"),
        Row(key: "editor.crop.cancel", english: "Cancel", chinese: "取消"),
        Row(key: "editor.attr.color", english: "Color", chinese: "颜色"),
        Row(key: "editor.color.red", english: "Red", chinese: "红色"),
        Row(key: "editor.color.orange", english: "Orange", chinese: "橙色"),
        Row(key: "editor.color.yellow", english: "Yellow", chinese: "黄色"),
        Row(key: "editor.color.green", english: "Green", chinese: "绿色"),
        Row(key: "editor.color.blue", english: "Blue", chinese: "蓝色"),
        Row(key: "editor.color.purple", english: "Purple", chinese: "紫色"),
        Row(key: "editor.color.black", english: "Black", chinese: "黑色"),
        Row(key: "editor.color.white", english: "White", chinese: "白色"),
        Row(key: "editor.attr.width", english: "Line width", chinese: "线宽"),
        Row(key: "editor.width.thin", english: "Thin", chinese: "细"),
        Row(key: "editor.width.medium", english: "Medium", chinese: "中"),
        Row(key: "editor.width.thick", english: "Thick", chinese: "粗"),
        Row(key: "editor.attr.fill", english: "Fill", chinese: "填充"),
        Row(key: "editor.attr.effect", english: "Effect", chinese: "效果"),
        Row(key: "editor.effect.pixelate", english: "Pixelate", chinese: "像素块"),
        Row(key: "editor.effect.blur", english: "Blur", chinese: "模糊"),
        Row(key: "editor.attr.strength", english: "Strength", chinese: "强度"),
        Row(key: "editor.strength.weak", english: "Low", chinese: "弱"),
        Row(key: "editor.strength.medium", english: "Medium", chinese: "中"),
        Row(key: "editor.strength.strong", english: "High", chinese: "强"),
        Row(key: "editor.attr.brush", english: "Brush", chinese: "笔刷"),
        Row(key: "editor.attr.dim", english: "Dim", chinese: "暗度"),
        Row(key: "editor.dim.weak", english: "Weak", chinese: "弱"),
        Row(key: "editor.dim.medium", english: "Medium", chinese: "中"),
        Row(key: "editor.dim.strong", english: "Strong", chinese: "强"),
        Row(key: "editor.attr.size", english: "Size", chinese: "字号"),
        Row(key: "editor.attr.background", english: "Background", chinese: "底色"),
        Row(key: "editor.text.a11y", english: "Text annotation", chinese: "文字标注"),
        Row(
            key: "editor.close.title", english: "Discard your changes?", chinese: "放弃修改？"),
        Row(
            key: "editor.close.message",
            english: "Changes that haven’t been copied or saved will be lost.",
            chinese: "尚未复制或保存的修改会丢失。"),
        Row(key: "editor.close.keep", english: "Keep Editing", chinese: "继续编辑"),
        Row(key: "editor.close.discard", english: "Discard", chinese: "放弃"),
        Row(
            key: "editor.saveFailed.message",
            english: "The screenshot couldn’t be saved to “%1$@”: %2$@",
            chinese: "截图没能保存到“%1$@”：%2$@"),
        Row(
            key: "alert.renderFailed.title", english: "Couldn’t make the edited image",
            chinese: "无法生成编辑后的图片"),
        Row(
            key: "alert.renderFailed.message",
            english: "The image couldn’t be drawn. Try again.", chinese: "没能画出这张图，请重试。"),
        Row(
            key: "alert.editFailed.title", english: "Couldn’t open the screenshot",
            chinese: "无法打开截图"),
        Row(key: "thumbnail.edit", english: "Click to Edit", chinese: "点击编辑"),
        Row(key: "recents.action.edit", english: "Edit", chinese: "编辑"),
        Row(
            key: "recents.hint",
            english: "Drag to another app · Click to edit · Keeps the last %lld",
            chinese: "拖动到其他 App · 单击编辑 · 仅保留最近 %lld 张"),
    ]

    @Test("every text of the specification is in the compiled catalog, in both languages")
    func textsMatchTheSpecification() throws {
        let languages = [("en", \Row.english), ("zh-Hans", \Row.chinese)]
        for (language, text) in languages {
            let bundle = try bundle(language)
            for row in Self.rows {
                let actual = bundle.localizedString(forKey: row.key, value: "<missing>", table: nil)
                #expect(actual == row[keyPath: text], "\(row.key) in \(language)")
            }
        }
    }

    @Test("the canvas is read out with its size and the number of annotations on it")
    func canvasLabel() throws {
        func label(_ count: Int, _ language: String, _ locale: Locale) throws -> String {
            EditorText.canvasAccessibilityLabel(
                pixelWidth: 3024, pixelHeight: 1964, annotationCount: count,
                bundle: try bundle(language), locale: locale)
        }

        // English tells one annotation from several; zero takes the plural, as it does in English.
        #expect(
            try label(0, "en", english) == "Screenshot, 3,024 × 1,964 pixels, 0 annotations")
        #expect(try label(1, "en", english) == "Screenshot, 3,024 × 1,964 pixels, 1 annotation")
        #expect(
            try label(2, "en", english) == "Screenshot, 3,024 × 1,964 pixels, 2 annotations")
        // Chinese has one form for all.
        #expect(try label(1, "zh-Hans", chinese) == "截图，3,024 × 1,964 像素，1 个标注")
        #expect(try label(12, "zh-Hans", chinese) == "截图，3,024 × 1,964 像素，12 个标注")
    }

    @Test("the zoom is written as a whole percent, from 5 to 1600")
    func zoomPercent() {
        #expect(EditorText.zoomPercent(for: 0.7009, locale: english) == "70%")
        #expect(EditorText.zoomPercent(for: 0.7099, locale: english) == "71%")
        #expect(EditorText.zoomPercent(for: 1, locale: english) == "100%")
        #expect(EditorText.zoomPercent(for: 0.05, locale: chinese) == "5%")
        #expect(EditorText.zoomPercent(for: 16, locale: chinese) == "1600%")
    }
}
