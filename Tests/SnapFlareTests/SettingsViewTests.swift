import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// What each page of the Settings window asks for. The window is as tall as the page it shows, so
/// a page that reports the wrong height is a window that is the wrong height. Nothing here creates
/// a window: the views are measured in a hosting view that is never shown.
@MainActor
@Suite("Settings pages")
struct SettingsViewTests {
    private func size(of view: some View) -> CGSize {
        NSHostingView(rootView: view).fittingSize
    }

    /// Where the recorders of a page are, from the top down: the middle of each, in points. The
    /// page is laid out at the size it asks for, in a hosting view that is never shown.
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

    /// A view laid out at the size it asks for, in a hosting view that is never shown, speaking
    /// English.
    private func laidOut(_ view: some View) -> NSHostingView<some View> {
        let host = NSHostingView(rootView: view.environment(\.locale, Self.english))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        return host
    }

    /// The controls of a kind in a laid-out view, from the top down.
    private func controls<Control: NSView>(
        _ kind: Control.Type, in host: NSView
    ) -> [Control] {
        var found: [Control] = []
        func collect(from parent: NSView) {
            for child in parent.subviews {
                if let control = child as? Control { found.append(control) }
                collect(from: child)
            }
        }
        collect(from: host)
        let sorted = found.sorted {
            host.convert($0.bounds, from: $0).midY < host.convert($1.bounds, from: $1).midY
        }
        return host.isFlipped ? sorted : sorted.reversed()
    }

    /// What a pop-up button of a page offers and shows.
    private struct PopUp: Equatable {
        let titles: [String]
        let chosen: String?
    }

    /// The pop-up buttons of a page, from the top down.
    private func popUps(of view: some View) -> [PopUp] {
        controls(NSPopUpButton.self, in: laidOut(view)).map {
            PopUp(titles: $0.itemTitles, chosen: $0.titleOfSelectedItem)
        }
    }

    /// What the editable text fields of a page show, from the top down: the fields the keyboard
    /// can go into, and that a window gives the focus to when it opens.
    private func editableTexts(of view: some View) -> [String] {
        controls(NSTextField.self, in: laidOut(view)).filter(\.isEditable).map(\.stringValue)
    }

    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")

    /// Every action with a shortcut: the defaults, and one the user set for each action that has
    /// none, the window and the scrolling capture (F-012).
    private static let everyShortcut = ShortcutSettings.previewEvery

    // MARK: - The tabs

    @Test("the tabs are General, Shortcuts, Permission and About, in that order, with their icons")
    func tabs() {
        #expect(SettingsTab.allCases == [.general, .shortcuts, .permission, .about])
        #expect(
            SettingsTab.allCases.map(\.symbol) == [
                "gearshape", "keyboard", "lock.shield", "info.circle",
            ])
    }

    @Test("every tab has a name in English and in Simplified Chinese")
    func tabNames() {
        let english = SettingsTab.allCases.map {
            RecentsText.string($0.titleKey, locale: Self.english)
        }
        let chinese = SettingsTab.allCases.map {
            RecentsText.string($0.titleKey, locale: Self.chinese)
        }

        #expect(english == ["General", "Shortcuts", "Permission", "About"])
        #expect(chinese == ["通用", "快捷键", "权限", "关于"])
    }

    // MARK: - Width

    @Test("every page is 480 points wide, whatever state it is in")
    func width() {
        let denied = PermissionState(permission: .fixed(.denied))
        let widths = [
            size(of: GeneralSettingsView(settings: .preview())).width,
            size(of: GeneralSettingsView(settings: .preview(custom: "/Gone", exists: false))).width,
            size(of: ShortcutSettingsView(settings: .preview())).width,
            size(of: ShortcutSettingsView(settings: .previewRecording())).width,
            size(of: PermissionSettingsView(state: denied)).width,
            size(
                of: PermissionSettingsView(state: PermissionState(permission: .fixed(.granted)))
            ).width,
            size(of: AboutSettingsView(info: AboutInfo(infoDictionary: nil))).width,
        ]

        #expect(widths.allSatisfy { $0 == SettingsView.width })
        #expect(SettingsView.width == 480)
    }

    // MARK: - About

    /// A picture of one color, 512 points square: about as large as what the icon file holds, so
    /// that a page which took over the size of its picture would show.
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

    @Test("the About page shows the icon at the top and in the middle, 96 points square")
    func aboutIcon() throws {
        let page = try #require(
            RenderedImage(
                AboutSettingsView(info: AboutInfo(infoDictionary: nil), icon: Self.solid(.red))))

        let down = page.runs(inColumn: page.width / 2, where: Self.isRed)
        let rows = try #require(down.first)
        #expect(down.count == 1)
        #expect(rows.count == 96)
        #expect(rows.lowerBound == 20)

        let across = page.runs(inRow: rows.lowerBound + 48, where: Self.isRed)
        #expect(across == [192..<288])
        #expect(page.width == 480)
    }

    @Test("the About page shows the icon of the running app unless it is given another")
    func aboutDefaultIcon() throws {
        let info = AboutInfo(infoDictionary: nil)
        let given = try #require(
            RenderedImage(
                AboutSettingsView(
                    info: info, icon: NSApplication.shared.applicationIconImage ?? NSImage())))
        let page = try #require(RenderedImage(AboutSettingsView(info: info)))
        let frame = CGRect(x: 192, y: CGFloat(page.height) - 116, width: 96, height: 96)

        // Something is drawn there, and it is the same thing.
        let drawn = (20..<116).reduce(0) { count, row in
            count + (192..<288).filter { !page.pixel(column: $0, row: row).isEmpty }.count
        }
        #expect(drawn > 1000)
        #expect(page.differences(from: given, in: frame) == 0)
    }

    @Test("the About page is as tall as its text and its icon, not as the picture of the icon")
    func aboutHeight() {
        let small = size(
            of: AboutSettingsView(
                info: AboutInfo(infoDictionary: nil), icon: Self.solid(.red, side: 64)))
        let large = size(
            of: AboutSettingsView(
                info: AboutInfo(infoDictionary: nil), icon: Self.solid(.red, side: 1024)))

        #expect(small == large)
        #expect(small.height < 300)
    }

    // MARK: - Permission

    @Test("the permission page shows the status when the permission is granted, not an empty page")
    func permissionShowsTheStatusWhenGranted() {
        // What the page would measure without the status row: only its padding.
        let empty = size(of: Color.clear.padding(20).frame(width: SettingsView.width))
        let granted = size(
            of: PermissionSettingsView(state: PermissionState(permission: .fixed(.granted))))

        #expect(granted.height > empty.height)
    }

    @Test("the permission page shows more when the permission is missing: the text and buttons")
    func permissionShowsMoreWhenDenied() {
        let granted = size(
            of: PermissionSettingsView(state: PermissionState(permission: .fixed(.granted))))
        let denied = size(
            of: PermissionSettingsView(state: PermissionState(permission: .fixed(.denied))))

        #expect(denied.height > granted.height)
    }

    @Test("the restart hint, which comes with the first try, makes the page taller")
    func permissionRestartHint() {
        let state = PermissionState(permission: .fixed(.denied))
        let before = size(of: PermissionSettingsView(state: state))

        state.requestAccess()

        #expect(size(of: PermissionSettingsView(state: state)).height > before.height)
    }

    // MARK: - Shortcuts

    @Test("recording adds the line that says how to cancel and clear")
    func recordingAddsALine() {
        let idle = size(of: ShortcutSettingsView(settings: .preview()))
        let recording = size(of: ShortcutSettingsView(settings: .previewRecording()))

        #expect(recording.height > idle.height)
    }

    @Test("a notice under the control makes the page taller")
    func noticeAddsALine() {
        let settings = ShortcutSettings.previewRecording()
        let before = size(of: ShortcutSettingsView(settings: settings))

        settings.handle(.notAShortcut)

        #expect(size(of: ShortcutSettingsView(settings: settings)).height > before.height)
    }

    @Test("the line for a shortcut that is not in effect makes the page taller, whichever row")
    func notInEffectAddsALine() {
        for kind in HotKeyAction.allCases {
            let settings = ShortcutSettings.preview(Self.everyShortcut)
            let before = size(of: ShortcutSettingsView(settings: settings))

            settings.registrationFailedAtLaunch(kind)

            #expect(size(of: ShortcutSettingsView(settings: settings)).height > before.height)
        }
    }

    @Test("a second shortcut that is not in effect makes the page taller again")
    func twoNotInEffect() {
        let settings = ShortcutSettings.preview()
        settings.registrationFailedAtLaunch(.region)
        let one = size(of: ShortcutSettingsView(settings: settings))

        settings.registrationFailedAtLaunch(.fullScreen)

        #expect(size(of: ShortcutSettingsView(settings: settings)).height > one.height)
    }

    @Test("the page holds a recorder for each of the five actions, one above the other")
    func fiveRows() {
        let height = size(of: ShortcutSettingsView(settings: .preview())).height

        // At least the five controls and the padding of the page, 20 points above and below. The
        // window and the scrolling captures have no shortcut by default, and their recorders are
        // there all the same.
        #expect(height >= 5 * RecorderField.size.height + 2 * 20)
    }

    @Test("the five rows are one list: nothing sits between the rows, whichever has no shortcut")
    func oneList() {
        let middles = recorderMiddles(of: ShortcutSettingsView(settings: .preview()))

        #expect(middles.count == 5)
        guard middles.count == 5 else { return }
        let steps = zip(middles, middles.dropFirst()).map { $1 - $0 }
        // Only the row of the Capture shortcut has a line under it, so only its step is longer;
        // the rows below it, two of which have no shortcut, are the same distance apart.
        #expect(steps[0] > steps[1])
        #expect(abs(steps[1] - steps[2]) < 0.5)
        #expect(abs(steps[2] - steps[3]) < 0.5)
    }

    @Test("the notice about a combination that was taken makes the page taller")
    func takenNoticeAddsALine() {
        let settings = ShortcutSettings.preview()
        settings.beginRecording(.window)
        let before = size(of: ShortcutSettingsView(settings: settings))

        settings.handle(.accept(.region))

        #expect(settings.notice == .taken(.region, from: .region))
        #expect(size(of: ShortcutSettingsView(settings: settings)).height > before.height)
    }

    // MARK: - General

    @Test("a chosen folder that is gone adds the line that says where screenshots go instead")
    func missingFolderAddsALine() {
        let present = size(of: GeneralSettingsView(settings: .preview(custom: "/Somewhere")))
        let gone = size(
            of: GeneralSettingsView(settings: .preview(custom: "/Somewhere", exists: false)))

        #expect(gone.height > present.height)
    }

    private static let fivePresets = ["1 day", "7 days", "30 days", "60 days", "90 days"]
    /// The language pop-up the General page also has (F-009, ADR-057): "follow the system"
    /// and the shipped languages, each under its own name.
    private static let languageMenu = PopUp(
        titles: ["Follow System", "English", "简体中文"], chosen: "Follow System")

    @Test("the page asks how long recent screenshots are kept with one pop-up of five, 7 chosen")
    func daysMenu() {
        let menus = popUps(of: GeneralSettingsView(settings: .preview()))

        #expect(menus == [PopUp(titles: Self.fivePresets, chosen: "7 days"), Self.languageMenu])
    }

    @Test("the pop-up shows the days that are in effect, whichever of the five they are")
    func daysMenuShowsTheDays() {
        for (days, title) in [(1, "1 day"), (30, "30 days"), (90, "90 days")] {
            let page = GeneralSettingsView(settings: .preview(recents: .preview(days: days)))
            #expect(
                popUps(of: page) == [
                    PopUp(titles: Self.fivePresets, chosen: title), Self.languageMenu,
                ],
                "\(days) days")
        }
    }

    @Test("days that are none of the five are offered as well, so that what is in effect is shown")
    func daysMenuOffersWhatIsInEffect() {
        let page = GeneralSettingsView(settings: .preview(recents: .preview(days: 14)))

        #expect(
            popUps(of: page) == [
                PopUp(
                    titles: ["1 day", "7 days", "14 days", "30 days", "60 days", "90 days"],
                    chosen: "14 days"),
                Self.languageMenu,
            ])
    }

    @Test("the page offers the language: follow the system and the shipped languages")
    func languageMenu() {
        let menus = popUps(of: GeneralSettingsView(settings: .preview()))
        #expect(menus.last == Self.languageMenu)
    }

    @Test("a page built again from the view it was built from shows the days in effect now")
    func daysMenuAfterTheDaysChanged() {
        let recents = RecentsSettings.preview(days: 7)
        // The window builds a tab again when it is shown again, from the view that was made the
        // first time, which was made when the days were 7.
        let section = RecentsSettingsView(settings: recents)
        #expect(popUps(of: section).map(\.chosen) == ["7 days"])

        #expect(recents.choose(30))

        #expect(popUps(of: section).map(\.chosen) == ["30 days"])
    }

    /// What the setting was asked and told, for a pop-up that is driven.
    @MainActor
    private final class Driven {
        var saved: [Int] = []
        var asked: [Int] = []
        var answer = true
    }

    /// Chooses the item titled `title` in the pop-up of the section, the way the pop-up reports a
    /// choice, then lets the view see it and answer it.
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
        // The view is told of the choice on the next turn of the run loop, and puts the pop-up
        // back on the one after it.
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

    @Test("the General page has no text field: nothing takes the keyboard when the window opens")
    func noTextField() {
        #expect(editableTexts(of: GeneralSettingsView(settings: .preview())) == [])
    }
}
