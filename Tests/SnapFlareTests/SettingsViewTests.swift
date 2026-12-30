import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What the redesigned Settings window asks for (F-009, M11.10 v2). Four pages in a fixed 660 × 420
/// window (392 of content plus the 28 pt title region); the page content grows with its state but
/// the window does not — it scrolls. Nothing here creates a window.
@MainActor
@Suite("Settings pages")
struct SettingsViewTests {
    private func size(of view: some View) -> CGSize {
        NSHostingView(rootView: view).fittingSize
    }

    private func detail(_ view: some View) -> some View {
        view.frame(width: SettingsView.detailWidth, alignment: .leading)
    }

    private func recorderMiddles(of view: some View) -> [CGFloat] {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        var fields: [RecorderField] = []
        func collect(from parent: NSView) {
            for child in parent.subviews {
                if let field = child as? RecorderField { fields.append(field) }
                collect(from: child)
            }
        }
        collect(from: host)
        let middles = fields.map { host.convert($0.bounds, from: $0).midY }
        return host.isFlipped ? middles.sorted() : middles.sorted(by: >)
    }

    private func laidOut(_ view: some View) -> NSHostingView<some View> {
        let host = NSHostingView(rootView: view.environment(\.locale, Self.english))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        return host
    }

    private func controls<Control: NSView>(_ kind: Control.Type, in host: NSView) -> [Control] {
        var found: [Control] = []
        func collect(from parent: NSView) {
            for child in parent.subviews {
                if let control = child as? Control { found.append(control) }
                collect(from: child)
            }
        }
        collect(from: host)
        let sorted = found.sorted {
            host.convert($0.bounds, from: $0).midY < host.convert($1.bounds, from: $0).midY
        }
        return host.isFlipped ? sorted : sorted.reversed()
    }

    private struct PopUp: Equatable {
        let titles: [String]
        let chosen: String?
    }

    private func popUps(of view: some View) -> [PopUp] {
        controls(NSPopUpButton.self, in: laidOut(view)).map {
            PopUp(titles: $0.itemTitles, chosen: $0.titleOfSelectedItem)
        }
    }

    /// The closed label of the "Save to" menu (a `Menu` of actions, bridged to an `NSButton`
    /// with a pull-down menu, not an `NSPopUpButton`).
    private func saveToTitle(of view: some View) -> String? {
        controls(NSPopUpButton.self, in: laidOut(view)).first?.title
    }

    private func editableTexts(of view: some View) -> [String] {
        controls(NSTextField.self, in: laidOut(view)).filter(\.isEditable).map(\.stringValue)
    }

    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")
    private static let everyShortcut = ShortcutSettings.previewEvery
    private static let granted = PermissionState(permission: .fixed(.granted))

    // MARK: - The pages

    @Test("the pages are General, Save & History, Shortcuts and About, in that order")
    func pages() {
        #expect(SettingsPage.allCases == [.general, .saveHistory, .shortcuts, .about])
        #expect(
            SettingsPage.allCases.map(\.symbol) == [
                "gearshape", "folder", "keyboard", "info.circle",
            ])
    }

    @Test("every page has a name in English and in Simplified Chinese")
    func pageNames() {
        let english = SettingsPage.allCases.map {
            RecentsText.string($0.titleKey, locale: Self.english)
        }
        let chinese = SettingsPage.allCases.map {
            RecentsText.string($0.titleKey, locale: Self.chinese)
        }
        #expect(english == ["General", "Save & History", "Shortcuts", "About"])
        #expect(chinese == ["通用", "保存与历史", "快捷键", "关于"])
    }

    @Test("the old Permission page and unknown identifiers map to General")
    func pageMapping() {
        #expect(SettingsPage.from(saved: "permission") == .general)
        #expect(SettingsPage.from(saved: "about") == .about)
        #expect(SettingsPage.from(saved: "saveHistory") == .saveHistory)
        #expect(SettingsPage.from(saved: "nonsense") == .general)
        #expect(SettingsPage.from(saved: nil) == .general)
    }

    // MARK: - The fixed window

    @Test("the window is 660 by 420, sidebar 160 and detail 500")
    func windowSize() {
        #expect(SettingsView.width == 660)
        #expect(SettingsView.contentHeight == 420)
        #expect(SettingsView.sidebarWidth == 160)
        #expect(SettingsView.detailWidth == 500)
        #expect(SettingsView.sidebarWidth + SettingsView.detailWidth == SettingsView.width)
    }

    // MARK: - About

    private static func solid(_ color: NSColor, side: CGFloat = 512) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            color.setFill()
            rect.fill()
            return true
        }
    }

    private static func isRed(_ pixel: RenderedImage.Pixel) -> Bool {
        pixel.alpha == 255 && pixel.red > 200 && pixel.green < 60 && pixel.blue < 60
    }

    private static func about(_ icon: NSImage) -> some View {
        AboutPage(info: AboutInfo(infoDictionary: nil), icon: icon).frame(width: 500, height: 380)
    }

    @Test("the About page shows the icon 80 points square, centered across and biased upward")
    func aboutIcon() throws {
        let page = try #require(RenderedImage(Self.about(Self.solid(.red))))
        let rows = try #require(page.runs(inColumn: page.width / 2, where: Self.isRed).first)
        #expect(page.runs(inColumn: page.width / 2, where: Self.isRed).count == 1)
        #expect(rows.count == 80)
        #expect(rows.lowerBound < 190)
        #expect(page.runs(inRow: rows.lowerBound + 40, where: Self.isRed) == [210..<290])
        #expect(page.width == 500)
    }

    @Test("the About page shows the icon of the running app unless it is given another")
    func aboutDefaultIcon() throws {
        let info = AboutInfo(infoDictionary: nil)
        let given = try #require(
            RenderedImage(
                AboutPage(info: info, icon: NSApplication.shared.applicationIconImage ?? NSImage())
                    .frame(width: 500, height: 380)))
        let page = try #require(RenderedImage(AboutPage(info: info).frame(width: 500, height: 380)))
        #expect(page.differences(from: given, in: CGRect(x: 0, y: 0, width: 500, height: 380)) == 0)
    }

    @Test("the About icon is 80 points whatever the size of the picture it is given")
    func aboutIconSide() throws {
        for side in [CGFloat(64), CGFloat(1024)] {
            let page = try #require(RenderedImage(Self.about(Self.solid(.red, side: side))))
            let rows = try #require(page.runs(inColumn: page.width / 2, where: Self.isRed).first)
            #expect(rows.count == 80, "source \(side)")
        }
    }

    // MARK: - Permission (now a card in General)

    @Test("the permission card shows more when the permission is missing: the guide and button")
    func permissionShowsMoreWhenDenied() {
        let granted = size(
            of: detail(PermissionCard(state: PermissionState(permission: .fixed(.granted)))))
        let denied = size(
            of: detail(PermissionCard(state: PermissionState(permission: .fixed(.denied)))))
        #expect(denied.height > granted.height)
    }

    @Test("the restart hint, which comes with the first try, makes the card taller")
    func permissionRestartHint() {
        let state = PermissionState(permission: .fixed(.denied))
        let before = size(of: detail(PermissionCard(state: state)))
        state.requestAccess()
        #expect(size(of: detail(PermissionCard(state: state))).height > before.height)
    }

    // MARK: - Shortcuts

    @Test("recording keeps the row height and leaves the other rows where they were")
    func recordingKeepsTheLayout() {
        let idle = detail(ShortcutsPage(settings: .preview()))
        let recording = detail(ShortcutsPage(settings: .previewRecording()))
        // The hint is inline (or at the foot of the card), never a new line under the row, so the
        // page is no taller and every recorder stays at the same height (F-009, M11.10).
        #expect(size(of: recording).height == size(of: idle).height)
        #expect(recorderMiddles(of: recording) == recorderMiddles(of: idle))
    }

    @Test("the recording hint is inline when it fits and at the foot of the card when it does not")
    func recordingHintPlacement() {
        #expect(RecordingHintPlacement.decide(available: 435, inlineIdeal: 350) == .inline)
        #expect(RecordingHintPlacement.decide(available: 435, inlineIdeal: 435) == .inline)
        #expect(RecordingHintPlacement.decide(available: 435, inlineIdeal: 454) == .foot)
    }

    @Test("a notice under the control makes the page taller")
    func noticeAddsALine() {
        let settings = ShortcutSettings.previewRecording()
        let before = size(of: detail(ShortcutsPage(settings: settings)))
        settings.handle(.notAShortcut)
        #expect(size(of: detail(ShortcutsPage(settings: settings))).height > before.height)
    }

    @Test("the line for a shortcut that is not in effect makes the page taller, whichever row")
    func notInEffectAddsALine() {
        for kind in HotKeyAction.allCases {
            let settings = ShortcutSettings.preview(Self.everyShortcut)
            let before = size(of: detail(ShortcutsPage(settings: settings)))
            settings.registrationFailedAtLaunch(kind)
            #expect(size(of: detail(ShortcutsPage(settings: settings))).height > before.height)
        }
    }

    @Test("the page holds a recorder for each of the five actions, one above the other")
    func fiveRows() {
        #expect(recorderMiddles(of: detail(ShortcutsPage(settings: .preview()))).count == 5)
    }

    @Test("the five rows are one list: only the Capture row has a standing line under it")
    func oneList() {
        let middles = recorderMiddles(of: detail(ShortcutsPage(settings: .preview())))
        #expect(middles.count == 5)
        guard middles.count == 5 else { return }
        let steps = zip(middles, middles.dropFirst()).map { $1 - $0 }
        #expect(steps[0] > steps[1])
        // The hairline (0.5 pt) dividers round to whole pixels at the test's 1x scale, so uniform
        // rows land within 1 pt of each other (on a 2x display 0.5 pt is one pixel, exact).
        #expect(abs(steps[1] - steps[2]) < 1.5)
        #expect(abs(steps[2] - steps[3]) < 1.5)
    }

    @Test("the notice about a combination that was taken makes the page taller")
    func takenNoticeAddsALine() {
        let settings = ShortcutSettings.preview()
        let before = size(of: detail(ShortcutsPage(settings: settings)))
        settings.beginRecording(.window)
        settings.handle(.accept(.region))
        #expect(settings.notice == .taken(.region, from: .region))
        #expect(size(of: detail(ShortcutsPage(settings: settings))).height > before.height)
    }

    // MARK: - General and Save & History

    @Test("a chosen folder that is gone adds the line that says where screenshots go instead")
    func missingFolderAddsALine() {
        let present = size(of: detail(SaveHistoryPage(settings: .preview(custom: "/Somewhere"))))
        let gone = size(
            of: detail(SaveHistoryPage(settings: .preview(custom: "/Somewhere", exists: false))))
        #expect(gone.height > present.height)
    }

    private static let fivePresets = ["1 day", "7 days", "30 days", "60 days", "90 days"]
    @Test("the toolbar picker names follow-the-system and each shipped language")
    func languageMenu() {
        for preference in LanguagePreference.allCases {
            let host = laidOut(LanguageToolbarPicker(store: .preview(preference)))
            let button = controls(NSButton.self, in: host).first
            #expect(button?.title == Self.languageName(preference), "\(preference)")
            #expect(button?.menu != nil, "\(preference)")
        }
    }

    private static func languageName(_ preference: LanguagePreference) -> String {
        preference.endonym
            ?? RecentsText.string("settings.general.language.system", locale: english)
    }

    @Test("the General page no longer carries the language row (it is in the window toolbar)")
    func generalHasNoLanguageRow() {
        let page = GeneralPage(settings: .preview(), permission: Self.granted)
        #expect(popUps(of: page).isEmpty)
    }

    @Test("the Save & History page has a Save to menu and a retention menu")
    func saveToAndDaysMenus() {
        let page = SaveHistoryPage(settings: .preview())
        let menus = popUps(of: page)
        #expect(menus.count == 2)
        #expect(menus[1] == PopUp(titles: Self.fivePresets, chosen: "7 days"))
        #expect(saveToTitle(of: page) == "Follow System")
    }

    @Test("a chosen folder is offered in the Save to menu and selected")
    func saveToShowsTheChosenFolder() {
        let page = SaveHistoryPage(settings: .preview(custom: "/Users/Shared/Shots"))
        #expect(saveToTitle(of: page) == "Shots")
    }

    @Test("the retention pop-up shows the days that are in effect, whichever of the five they are")
    func daysMenuShowsTheDays() {
        for (days, title) in [(1, "1 day"), (30, "30 days"), (90, "90 days")] {
            let page = SaveHistoryPage(settings: .preview(recents: .preview(days: days)))
            #expect(
                popUps(of: page)[1] == PopUp(titles: Self.fivePresets, chosen: title),
                "\(days) days")
        }
    }

    @Test("days that are none of the five are offered as well")
    func daysMenuOffersWhatIsInEffect() {
        let page = SaveHistoryPage(settings: .preview(recents: .preview(days: 14)))
        #expect(
            popUps(of: page)[1]
                == PopUp(
                    titles: ["1 day", "7 days", "14 days", "30 days", "60 days", "90 days"],
                    chosen: "14 days"))
    }

    @Test("a page built again from the view it was built from shows the days in effect now")
    func daysMenuAfterTheDaysChanged() async {
        let recents = RecentsSettings.preview(days: 7)
        let section = RecentsSettingsView(settings: recents)
        #expect(popUps(of: section).map(\.chosen) == ["7 days"])
        #expect(await recents.choose(30))
        #expect(popUps(of: section).map(\.chosen) == ["30 days"])
    }

    @MainActor
    private final class Driven {
        var saved: [Int] = []
        var asked: [Int] = []
        var answer = true
    }

    private func choose(
        _ title: String, from days: Int, driven: Driven
    ) async throws -> (setting: RecentsSettings, menu: NSPopUpButton) {
        let setting = RecentsSettings(
            days: days, save: { driven.saved.append($0) }, affected: { _, _ in 4 },
            confirm: { days, _ in
                driven.asked.append(days)
                return driven.answer
            }, applied: {})
        let host = laidOut(RecentsSettingsView(settings: setting))
        let menu = try #require(controls(NSPopUpButton.self, in: host).first)
        let index = try #require(menu.itemTitles.firstIndex(of: title))
        menu.menu?.performActionForItem(at: index)
        for _ in 0..<40 where driven.asked.isEmpty && driven.saved.isEmpty {
            try await Task.sleep(for: .milliseconds(50))
        }
        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        return (setting, menu)
    }

    @Test("a choice in the pop-up is the setting, and the pop-up shows it")
    func choosingInThePopUp() async throws {
        let driven = Driven()
        let (setting, menu) = try await choose("30 days", from: 7, driven: driven)
        #expect(driven.asked.isEmpty)
        #expect(driven.saved == [30])
        #expect(setting.days == 30)
        #expect(menu.titleOfSelectedItem == "30 days")
    }

    @Test("fewer days that delete screenshots are asked about, and shown when the user agrees")
    func agreeingInThePopUp() async throws {
        let driven = Driven()
        let (setting, menu) = try await choose("1 day", from: 7, driven: driven)
        #expect(driven.asked == [1])
        #expect(driven.saved == [1])
        #expect(setting.days == 1)
        #expect(menu.titleOfSelectedItem == "1 day")
    }

    @Test("a choice that is declined puts the pop-up back to the days in effect")
    func decliningInThePopUp() async throws {
        let driven = Driven()
        driven.answer = false
        let (setting, menu) = try await choose("30 days", from: 90, driven: driven)
        #expect(driven.asked == [30])
        #expect(driven.saved.isEmpty)
        #expect(setting.days == 90)
        #expect(menu.titleOfSelectedItem == "90 days")
    }

    @Test("the General and Save & History pages have no text field")
    func noTextField() {
        #expect(
            editableTexts(of: GeneralPage(settings: .preview(), permission: Self.granted)) == [])
        #expect(editableTexts(of: SaveHistoryPage(settings: .preview())) == [])
    }
}
