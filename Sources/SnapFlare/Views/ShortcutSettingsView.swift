import Carbon.HIToolbox
import SwiftUI

/// The shortcut tab of Settings: the shortcuts of the four captures and of the drawer of the
/// recent screenshots, recorded here (F-009, F-013).
///
/// The five are listed alike. The window and the scrolling captures have no shortcut until the
/// user records one, and the page does not say so or ask for one: a row that is not set is plain
/// to see (F-012).
struct ShortcutSettingsView: View {
    @ObservedObject var settings: ShortcutSettings
    var names: KeyNames = .live

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(HotKeyAction.allCases, id: \.self) { kind in
                ShortcutRow(settings: settings, kind: kind, names: names)
            }

            Text("settings.shortcuts.troubleshoot", bundle: .snapflare)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: SettingsView.width, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // Leaving the tab lets go of the keyboard, and the notice has been read.
        .onDisappear {
            settings.cancelRecording()
            settings.clearNotice()
        }
    }
}

/// One action of the page: its name, its recorder and Restore Default, and what there is to say
/// under it: the hint while it records, the notice that is about it, the warning that its shortcut
/// is not in effect.
private struct ShortcutRow: View {
    @ObservedObject var settings: ShortcutSettings
    let kind: HotKeyAction
    let names: KeyNames
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text(SettingsText.actionName(for: kind, locale: locale))
                Spacer(minLength: 0)
                ShortcutRecorderView(settings: settings, kind: kind, names: names)
                    .frame(width: RecorderField.size.width, height: RecorderField.size.height)
                Button {
                    settings.resetToDefault(kind)
                } label: {
                    Text("settings.shortcuts.reset", bundle: .snapflare)
                }
                .disabled(!settings.canReset(kind) || settings.isRecording)
            }

            if let detail = SettingsText.detail(for: kind, locale: locale) {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if settings.isRecording(kind) {
                Text("settings.shortcuts.recorder.hint", bundle: .snapflare)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if settings.noticeKind == kind, let notice = settings.notice {
                Text(
                    SettingsText.message(
                        for: notice, shortcut: { names.string(for: $0) }, locale: locale)
                )
                .font(.callout)
                .foregroundStyle(color(of: notice))
                .fixedSize(horizontal: false, vertical: true)
            }
            if settings.isNotInEffect(kind), let binding = settings.binding(for: kind) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(
                        SettingsText.notInEffect(
                            shortcut: names.string(for: binding), locale: locale)
                    )
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button {
                        settings.retry(kind)
                    } label: {
                        Text("alert.button.tryAgain", bundle: .snapflare)
                    }
                }
            }
        }
    }

    /// A combination that was turned down is red. One that was taken from another capture is
    /// orange: it worked, and that capture has no shortcut for now.
    private func color(of notice: ShortcutSettings.Notice) -> Color {
        switch notice {
        case .notAShortcut, .system, .refused: .red
        case .taken: .orange
        }
    }
}

extension ShortcutSettings {
    /// The default shortcut of every action that has one.
    static let previewDefaults: [Kind: HotKeyBinding] = Dictionary(
        uniqueKeysWithValues: Kind.allCases.compactMap { kind in
            kind.defaultBinding.map { (kind, $0) }
        })

    /// A shortcut on every row: the defaults, and one the user set for each action that has
    /// none.
    static let previewEvery: [Kind: HotKeyBinding] = previewDefaults.merging([
        .window: HotKeyBinding(keyCode: UInt32(kVK_ANSI_S), modifiers: [.control, .option]),
        .scroll: HotKeyBinding(keyCode: UInt32(kVK_ANSI_F), modifiers: [.control, .option]),
    ]) { $1 }

    /// A function key on every row, three of them with no modifier at all (ADR-038).
    static let previewFunctionKeys: [Kind: HotKeyBinding] = [
        .region: HotKeyBinding(keyCode: UInt32(kVK_F1), modifiers: []),
        .window: HotKeyBinding(keyCode: UInt32(kVK_F2), modifiers: [.shift]),
        .fullScreen: HotKeyBinding(keyCode: UInt32(kVK_F3), modifiers: []),
        .scroll: HotKeyBinding(keyCode: UInt32(kVK_F13), modifiers: []),
        .recents: HotKeyBinding(keyCode: UInt32(kVK_F20), modifiers: []),
    ]

    /// A page for previews: nothing is registered or saved anywhere.
    ///
    /// - Parameters:
    ///   - bindings: The saved shortcuts; a capture that is not in it has none.
    ///   - systemShortcuts: The combinations macOS keeps for itself.
    ///   - refusing: A combination macOS refuses to register.
    static func preview(
        _ bindings: [Kind: HotKeyBinding] = previewDefaults, systemShortcuts: [HotKeyBinding] = [],
        refusing: HotKeyBinding? = nil
    ) -> ShortcutSettings {
        ShortcutSettings(
            bindings: bindings,
            register: { _, binding in
                if binding == refusing { throw HotKey.Failure.registrationFailed(-1) }
            },
            unregister: { _ in }, systemShortcuts: { systemShortcuts }, save: { _, _ in })
    }

    /// A page that is recording one row, with the prompt showing.
    static func previewRecording(_ kind: Kind = .region) -> ShortcutSettings {
        let settings = preview()
        settings.beginRecording(kind)
        return settings
    }
}

extension HotKeyBinding {
    /// ⌃→, which macOS keeps for itself (Mission Control).
    fileprivate static let previewSystem = HotKeyBinding(
        keyCode: UInt32(kVK_RightArrow), modifiers: [.control])
    /// ⌘⇧K, a combination for previews to refuse.
    fileprivate static let previewRefused = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_K), modifiers: [.command, .shift])
}

extension ShortcutSettings {
    /// A page where the window capture was given the combination of the region capture.
    fileprivate static func previewTaken() -> ShortcutSettings {
        let settings = preview()
        settings.beginRecording(.window)
        settings.handle(.accept(.region))
        return settings
    }

    /// A page where macOS keeps the combination that was just recorded for the window capture.
    fileprivate static func previewSystem() -> ShortcutSettings {
        let settings = preview(systemShortcuts: [.previewSystem])
        settings.beginRecording(.window)
        settings.handle(.accept(.previewSystem))
        return settings
    }
}

#Preview("Shortcuts: defaults, the window and the scrolling capture have none") {
    ShortcutSettingsView(settings: .preview())
}

#Preview("Shortcuts: defaults, Simplified Chinese") {
    ShortcutSettingsView(settings: .preview())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: all set") {
    ShortcutSettingsView(settings: .preview(ShortcutSettings.previewEvery))
}

#Preview("Shortcuts: scrolling shortcut set") {
    ShortcutSettingsView(
        settings: .preview(
            ShortcutSettings.previewDefaults.merging([
                .scroll: HotKeyBinding(keyCode: UInt32(kVK_ANSI_F), modifiers: [.control, .option])
            ]) { $1 }))
}

#Preview("Shortcuts: all set, Simplified Chinese") {
    ShortcutSettingsView(settings: .preview(ShortcutSettings.previewEvery))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: one not set") {
    ShortcutSettingsView(
        settings: .preview(ShortcutSettings.previewEvery.filter { $0.key != .region }))
}

#Preview("Shortcuts: other combinations") {
    ShortcutSettingsView(
        settings: .preview([
            .region: HotKeyBinding(keyCode: UInt32(kVK_F13), modifiers: [.command, .shift]),
            .window: HotKeyBinding(keyCode: UInt32(kVK_F14), modifiers: [.command, .shift]),
            .fullScreen: HotKeyBinding(keyCode: UInt32(kVK_F15), modifiers: [.command, .shift]),
            .scroll: HotKeyBinding(keyCode: UInt32(kVK_F16), modifiers: [.command, .shift]),
            .recents: HotKeyBinding(keyCode: UInt32(kVK_F17), modifiers: [.command, .shift]),
        ]))
}

/// The state the rule of ADR-038 made possible: function keys with no modifier at all.
#Preview("Shortcuts: function keys with no modifier") {
    ShortcutSettingsView(settings: .preview(ShortcutSettings.previewFunctionKeys))
}

#Preview("Shortcuts: function keys with no modifier, Simplified Chinese") {
    ShortcutSettingsView(settings: .preview(ShortcutSettings.previewFunctionKeys))
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: recording") {
    ShortcutSettingsView(settings: .previewRecording())
}

#Preview("Shortcuts: not a shortcut on its own") {
    let settings = ShortcutSettings.previewRecording(.window)
    settings.handle(.notAShortcut)
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcuts: macOS keeps it") {
    ShortcutSettingsView(settings: .previewSystem())
}

#Preview("Shortcuts: macOS refused it") {
    let settings = ShortcutSettings.preview(refusing: .previewRefused)
    settings.beginRecording(.window)
    settings.handle(.accept(.previewRefused))
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcuts: taken from another capture") {
    ShortcutSettingsView(settings: .previewTaken())
}

#Preview("Shortcuts: not in effect") {
    let settings = ShortcutSettings.preview()
    settings.registrationFailedAtLaunch(.region)
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcuts: refused, and another not in effect") {
    let settings = ShortcutSettings.preview(refusing: .previewRefused)
    settings.registrationFailedAtLaunch(.region)
    settings.registrationFailedAtLaunch(.fullScreen)
    settings.beginRecording(.window)
    settings.handle(.accept(.previewRefused))
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcuts: taken, dark") {
    ShortcutSettingsView(settings: .previewTaken())
        .preferredColorScheme(.dark)
}

#Preview("Shortcuts: recording, dark") {
    ShortcutSettingsView(settings: .previewRecording())
        .preferredColorScheme(.dark)
}

#Preview("Shortcuts: macOS keeps it, dark") {
    ShortcutSettingsView(settings: .previewSystem())
        .preferredColorScheme(.dark)
}

#Preview("Shortcuts: taken, Simplified Chinese") {
    ShortcutSettingsView(settings: .previewTaken())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: not in effect, Simplified Chinese") {
    let settings = ShortcutSettings.preview()
    settings.registrationFailedAtLaunch(.region)
    return ShortcutSettingsView(settings: settings)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: macOS keeps it, Simplified Chinese") {
    ShortcutSettingsView(settings: .previewSystem())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
