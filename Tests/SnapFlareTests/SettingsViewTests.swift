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

    /// What the editable text fields of a page show, from the top down. The page is laid out at
    /// the size it asks for, in a hosting view that is never shown.
    private func numberFields(of view: some View) -> [String] {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        host.layoutSubtreeIfNeeded()
        var fields: [NSTextField] = []
        func collect(from parent: NSView) {
            for child in parent.subviews {
                if let field = child as? NSTextField, field.isEditable { fields.append(field) }
                collect(from: child)
            }
        }
        collect(from: host)
        let sorted = fields.sorted {
            host.convert($0.bounds, from: $0).midY < host.convert($1.bounds, from: $1).midY
        }
        return (host.isFlipped ? sorted : sorted.reversed()).map(\.stringValue)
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

        settings.handle(.needsModifier)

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

    @Test("the page has one field for the days the recent screenshots are kept, with 7 in it")
    func daysField() {
        #expect(numberFields(of: GeneralSettingsView(settings: .preview())) == ["7"])
    }

    @Test("the field shows the days that are in effect, whichever they are")
    func daysFieldShowsTheDays() {
        for days in [1, 30, 365] {
            let page = GeneralSettingsView(settings: .preview(recents: .preview(days: days)))
            #expect(numberFields(of: page) == [String(days)], "\(days) days")
        }
    }

    @Test("a number typed and not yet counted is what the field shows, not the days in effect")
    func daysFieldShowsTheDraft() {
        let recents = RecentsSettings.preview(days: 7)
        recents.type("12")

        #expect(numberFields(of: RecentsSettingsView(settings: recents)) == ["12"])
        #expect(recents.days == 7)
    }
}
