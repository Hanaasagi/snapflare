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
        // The decoration (M10.3).
        Row(key: "editor.action.decorate", english: "Decorate", chinese: "装饰"),
        Row(
            key: "editor.action.decorate.help",
            english: "Decorate: background, padding, corners, shadow. Click to open the panel.",
            chinese: "装饰：背景、边距、圆角、阴影。点击展开面板。"),
        Row(
            key: "editor.action.decorate.hide.help",
            english: "Close the decoration panel.", chinese: "收起装饰面板。"),
        Row(key: "editor.decorate.title", english: "Decorate", chinese: "装饰"),
        Row(key: "editor.decorate.background", english: "Background", chinese: "背景"),
        Row(key: "editor.decorate.section.picture", english: "Desktop Picture", chinese: "桌面图片"),
        Row(key: "editor.decorate.none", english: "None (transparent)", chinese: "无（透明）"),
        Row(key: "editor.decorate.solid.white", english: "White", chinese: "白色"),
        Row(key: "editor.decorate.solid.silver", english: "Light gray", chinese: "浅灰"),
        Row(key: "editor.decorate.solid.charcoal", english: "Charcoal", chinese: "深灰"),
        Row(key: "editor.decorate.solid.blue", english: "Blue", chinese: "蓝色"),
        Row(key: "editor.decorate.solid.orange", english: "Orange", chinese: "橙色"),
        Row(key: "editor.decorate.solid.green", english: "Green", chinese: "绿色"),
        Row(key: "editor.decorate.gradient.indigo", english: "Indigo", chinese: "靛蓝"),
        Row(key: "editor.decorate.gradient.rose", english: "Rose", chinese: "玫瑰"),
        Row(key: "editor.decorate.gradient.aqua", english: "Aqua", chinese: "水蓝"),
        Row(key: "editor.decorate.gradient.sunset", english: "Sunset", chinese: "日落"),
        Row(key: "editor.decorate.gradient.midnight", english: "Midnight", chinese: "午夜"),
        Row(key: "editor.decorate.gradient.lime", english: "Lime", chinese: "青柠"),
        Row(key: "editor.decorate.gradient.lavender", english: "Lavender", chinese: "薰衣草"),
        Row(key: "editor.decorate.gradient.graphite", english: "Graphite", chinese: "石墨"),
        Row(key: "editor.decorate.custom", english: "Custom color…", chinese: "自定义颜色…"),
        Row(
            key: "editor.decorate.custom.color", english: "Custom color %@",
            chinese: "自定义颜色 %@"),
        Row(key: "editor.decorate.customImage", english: "Custom image", chinese: "自定义图片"),
        Row(
            key: "editor.decorate.customImage.choose", english: "Choose an image…",
            chinese: "选择图片…"),
        Row(
            key: "editor.decorate.customImage.failed",
            english:
                "That file could not be read as a picture (it may not be one, or it may be damaged).",
            chinese: "没能把这个文件当作图片读取（可能不是图片，或者文件已损坏）。"),
        Row(
            key: "editor.decorate.customImage.panel.message",
            english: "Choose a picture for the background of the decoration.",
            chinese: "选一张图片，作为装饰的背景。"),
        Row(
            key: "editor.decorate.customImage.panel.prompt", english: "Choose", chinese: "选择"),
        Row(key: "editor.decorate.wallpaper", english: "Current wallpaper", chinese: "当前壁纸"),
        Row(
            key: "editor.decorate.wallpaper.note",
            english:
                "A still of the wallpaper at the moment the panel opened; after changing the wallpaper, reopen the panel to refresh.",
            chinese: "打开面板那一刻的壁纸的静态画面；换了壁纸，重新打开面板才会更新。"),
        Row(
            key: "editor.decorate.wallpaper.loading",
            english: "Getting the wallpaper…",
            chinese: "正在取壁纸…"),
        Row(
            key: "editor.decorate.wallpaper.unavailable",
            english:
                "Could not get the current wallpaper (Screen Recording may be off, or the capture failed just now).",
            chinese: "没能取到当前壁纸（可能没有屏幕录制权限，或这一刻截取失败）。"),
        Row(key: "editor.decorate.margin", english: "Padding", chinese: "边距"),
        Row(key: "editor.decorate.corners", english: "Corners", chinese: "圆角"),
        Row(key: "editor.decorate.shadow", english: "Shadow", chinese: "阴影"),
        Row(key: "editor.decorate.size", english: "Output size", chinese: "导出尺寸"),
        Row(key: "editor.decorate.reset", english: "Reset", chinese: "恢复默认"),
        Row(
            key: "editor.decorate.note.reduced",
            english:
                "The picture is large, so the padding was reduced to %lld pt to stay under 80 million pixels.",
            chinese: "图很大，边距已减到 %lld pt，才不超过 8000 万像素。"),
        Row(
            key: "editor.decorate.note.shadowCut",
            english: "The padding is smaller than the shadow, so part of the shadow is cut off.",
            chinese: "边距比阴影小，阴影的一部分会被裁掉。"),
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

    @Test("the note of a reduced padding says the padding that is drawn, in the language asked for")
    func reducedMarginNote() {
        #expect(
            EditorText.reducedMarginNote(13, locale: english)
                == "The picture is large, so the padding was reduced to 13 pt to stay under 80 million pixels."
        )
        #expect(
            EditorText.reducedMarginNote(0, locale: chinese)
                == "图很大，边距已减到 0 pt，才不超过 8000 万像素。")
    }

    @Test(
        "the custom swatch is called after its color in capitals while it has one, in either language"
    )
    func customColorName() {
        let teal = DecorationColor.standard
        #expect(EditorText.customColorName(teal, locale: english) == "Custom color #14B8A6")
        #expect(EditorText.customColorName(teal, locale: chinese) == "自定义颜色 #14B8A6")
        let low = DecorationColor(1, 2, 171)
        #expect(EditorText.customColorName(low, locale: english) == "Custom color #0102AB")
    }

    @Test("the custom swatch with no color yet says that it asks for one")
    func customColorNameWithNone() {
        #expect(EditorText.customColorName(nil, locale: english) == "Custom color…")
        #expect(EditorText.customColorName(nil, locale: chinese) == "自定义颜色…")
    }

    @Test(
        "the swatch of the picture is called what it does: it asks while empty, and names the picture"
    )
    func customImageName() {
        #expect(EditorText.customImageName(hasImage: false, locale: english) == "Choose an image…")
        #expect(EditorText.customImageName(hasImage: false, locale: chinese) == "选择图片…")
        #expect(EditorText.customImageName(hasImage: true, locale: english) == "Custom image")
        #expect(EditorText.customImageName(hasImage: true, locale: chinese) == "自定义图片")
    }

    @Test("the cap that the note names, 80 million pixels, is the cap that is enforced")
    func reducedMarginNoteNamesTheCap() {
        #expect(DecorationGeometry.maximumPixels == 80_000_000)
    }
}
