import Carbon.HIToolbox
import SwiftUI

/// The Shortcuts page of the redesigned Settings (F-009, F-013, M11.10): one card with the five
/// actions, each a name, a recorder and a per-row Restore Default icon that only shows when the
/// binding differs from the default. The region capture's standing hint spans its row; the
/// troubleshooting note moved into a help popover under the card.
///
/// Recording, clearing, the conflict notices and retry keep the existing behavior
/// (`ShortcutSettings`); the redesign only changes the layout.
struct ShortcutsPage: View {
    @ObservedObject var settings: ShortcutSettings
    var names: KeyNames = .live

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                ForEach(Array(HotKeyAction.allCases.enumerated()), id: \.element) { index, kind in
                    if index > 0 { SettingsRowDivider() }
                    ShortcutRow(settings: settings, kind: kind, names: names)
                }
            }
            HStack {
                SettingsHelpLink(
                    label: "settings.shortcuts.troubleshoot.link",
                    text: "settings.shortcuts.troubleshoot")
                Spacer(minLength: 0)
            }
        }
        // Leaving the page lets go of the keyboard, and the notice has been read.
        .onDisappear {
            settings.cancelRecording()
            settings.clearNotice()
        }
    }
}

/// One action: its name, its recorder and the Restore Default icon (or an empty 28 pt slot), and
/// what there is to say under it: the standing hint, the recording prompt, the notice, the warning
/// that its shortcut is not in effect.
private struct ShortcutRow: View {
    @ObservedObject var settings: ShortcutSettings
    let kind: HotKeyAction
    let names: KeyNames
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text(SettingsText.actionName(for: kind, locale: locale))
                    .font(.system(size: 13))
                Spacer(minLength: 12)
                ShortcutRecorderView(settings: settings, kind: kind, names: names)
                    .frame(width: RecorderField.size.width, height: RecorderField.size.height)
                resetSlot
            }

            if let detail = SettingsText.detail(for: kind, locale: locale) {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if settings.isRecording(kind) {
                Text("settings.shortcuts.recorder.hint", bundle: .snapflare)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            if settings.noticeKind == kind, let notice = settings.notice {
                Text(
                    SettingsText.message(
                        for: notice, shortcut: { names.string(for: $0) }, locale: locale)
                )
                .font(.system(size: 12))
                .foregroundStyle(color(of: notice))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if settings.isNotInEffect(kind), let binding = settings.binding(for: kind) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(
                        SettingsText.notInEffect(
                            shortcut: names.string(for: binding), locale: locale)
                    )
                    .font(.system(size: 12))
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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 48, alignment: .center)
    }

    /// The Restore Default icon, shown only when the binding differs from the default. The 28 pt
    /// slot is always there, so the recorder does not jump; empty, it is not clickable or focusable.
    private var resetSlot: some View {
        ZStack {
            if settings.canReset(kind), !settings.isRecording {
                Button {
                    settings.resetToDefault(kind)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .help(Text("settings.shortcuts.reset", bundle: .snapflare))
                .accessibilityLabel(Text(SettingsText.resetA11y(for: kind, locale: locale)))
            }
        }
        .frame(width: 28, height: 28)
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

    /// A shortcut on every row: the defaults, and one the user set for each action that has none.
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

#Preview("Shortcuts: defaults") {
    ShortcutsPage(settings: .preview()).padding(24).frame(width: 516)
}
#Preview("Shortcuts: all set") {
    ShortcutsPage(settings: .preview(ShortcutSettings.previewEvery)).padding(24).frame(width: 516)
}
#Preview("Shortcuts: function keys, no modifier") {
    ShortcutsPage(settings: .preview(ShortcutSettings.previewFunctionKeys)).padding(24).frame(width: 516)
}
#Preview("Shortcuts: recording") {
    ShortcutsPage(settings: .previewRecording()).padding(24).frame(width: 516)
}
#Preview("Shortcuts: taken from another capture") {
    ShortcutsPage(settings: .previewTaken()).padding(24).frame(width: 516)
}
#Preview("Shortcuts: not in effect") {
    let settings = ShortcutSettings.preview()
    settings.registrationFailedAtLaunch(.region)
    return ShortcutsPage(settings: settings).padding(24).frame(width: 516)
}
#Preview("Shortcuts: dark") {
    ShortcutsPage(settings: .preview(ShortcutSettings.previewEvery)).padding(24).frame(width: 516)
        .preferredColorScheme(.dark)
}
#Preview("Shortcuts: Simplified Chinese") {
    ShortcutsPage(settings: .preview()).padding(24).frame(width: 516)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
