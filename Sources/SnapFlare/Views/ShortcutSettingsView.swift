import Carbon.HIToolbox
import SwiftUI

/// The shortcut tab of Settings: the full-screen capture shortcut, recorded here (F-009).
struct ShortcutSettingsView: View {
    @ObservedObject var settings: ShortcutSettings
    var names: KeyNames = .live
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("settings.shortcuts.fullScreen.label", bundle: .snapflare)
                Spacer(minLength: 0)
                ShortcutRecorderView(settings: settings, names: names)
                    .frame(width: RecorderField.size.width, height: RecorderField.size.height)
                Button {
                    settings.resetToDefault()
                } label: {
                    Text("settings.shortcuts.reset", bundle: .snapflare)
                }
                .disabled(!settings.canReset || settings.isRecording)
            }

            if settings.isRecording {
                Text("settings.shortcuts.recorder.hint", bundle: .snapflare)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let notice = settings.notice {
                Text(
                    SettingsText.message(
                        for: notice, shortcut: { names.string(for: $0) }, locale: locale)
                )
                .font(.callout)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
            }
            if settings.notInEffect, let binding = settings.binding {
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
                        settings.retry()
                    } label: {
                        Text("alert.button.tryAgain", bundle: .snapflare)
                    }
                }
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

extension ShortcutSettings {
    /// A page for previews: nothing is registered or saved anywhere.
    ///
    /// - Parameters:
    ///   - binding: The saved shortcut.
    ///   - systemShortcuts: The combinations macOS keeps for itself.
    ///   - refusing: A combination macOS refuses to register.
    static func preview(
        _ binding: HotKeyBinding? = .fullScreen, systemShortcuts: [HotKeyBinding] = [],
        refusing: HotKeyBinding? = nil
    ) -> ShortcutSettings {
        ShortcutSettings(
            binding: binding,
            register: { if $0 == refusing { throw HotKey.Failure.registrationFailed(-1) } },
            unregister: {}, systemShortcuts: { systemShortcuts }, save: { _ in })
    }

    /// A page that is recording, with the prompt showing.
    static func previewRecording() -> ShortcutSettings {
        let settings = preview()
        settings.beginRecording()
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

#Preview("Shortcut: set") {
    ShortcutSettingsView(settings: .preview())
}

#Preview("Shortcut: not set") {
    ShortcutSettingsView(settings: .preview(nil))
}

#Preview("Shortcut: another one") {
    ShortcutSettingsView(
        settings: .preview(HotKeyBinding(keyCode: UInt32(kVK_F13), modifiers: [.command, .shift])))
}

#Preview("Shortcut: recording") {
    ShortcutSettingsView(settings: .previewRecording())
}

#Preview("Shortcut: needs a modifier") {
    let settings = ShortcutSettings.previewRecording()
    settings.handle(.needsModifier)
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcut: macOS keeps it") {
    let settings = ShortcutSettings.preview(systemShortcuts: [.previewSystem])
    settings.beginRecording()
    settings.handle(.accept(.previewSystem))
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcut: macOS refused it") {
    let settings = ShortcutSettings.preview(refusing: .previewRefused)
    settings.beginRecording()
    settings.handle(.accept(.previewRefused))
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcut: not in effect") {
    let settings = ShortcutSettings.preview()
    settings.registrationFailedAtLaunch()
    return ShortcutSettingsView(settings: settings)
}

#Preview("Shortcut: dark") {
    let settings = ShortcutSettings.preview(systemShortcuts: [.previewSystem])
    settings.beginRecording()
    settings.handle(.accept(.previewSystem))
    return ShortcutSettingsView(settings: settings)
        .preferredColorScheme(.dark)
}

#Preview("Shortcut: recording, dark") {
    ShortcutSettingsView(settings: .previewRecording())
        .preferredColorScheme(.dark)
}

#Preview("Shortcut: not in effect, Simplified Chinese") {
    let settings = ShortcutSettings.preview()
    settings.registrationFailedAtLaunch()
    return ShortcutSettingsView(settings: settings)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcut: macOS keeps it, Simplified Chinese") {
    let settings = ShortcutSettings.preview(systemShortcuts: [.previewSystem])
    settings.beginRecording()
    settings.handle(.accept(.previewSystem))
    return ShortcutSettingsView(settings: settings)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
