import Carbon.HIToolbox
import SwiftUI

/// The shortcut tab of Settings: the shortcuts of the four captures, recorded here (F-009).
///
/// The shortcut that goes straight to a capture the Capture shortcut also reaches, with Space, is
/// listed apart and may stay empty (F-012).
struct ShortcutSettingsView: View {
    @ObservedObject var settings: ShortcutSettings
    var names: KeyNames = .live
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(ScreenshotCaptureKind.allCases.filter { !$0.isDirectEntry }, id: \.self) {
                ShortcutRow(settings: settings, kind: $0, names: names)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(SettingsText.directTitle(locale: locale))
                    .font(.headline)
                Text(SettingsText.directDetail(locale: locale))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(ScreenshotCaptureKind.allCases.filter(\.isDirectEntry), id: \.self) {
                ShortcutRow(settings: settings, kind: $0, names: names)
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

/// One capture of the page: its name, its recorder and Restore Default, and what there is to say
/// under it: the hint while it records, the notice that is about it, the warning that its shortcut
/// is not in effect.
private struct ShortcutRow: View {
    @ObservedObject var settings: ShortcutSettings
    let kind: ScreenshotCaptureKind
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
        case .needsModifier, .system, .refused: .red
        case .taken: .orange
        }
    }
}

extension ShortcutSettings {
    /// The default shortcut of every capture that has one.
    static let previewDefaults: [Kind: HotKeyBinding] = Dictionary(
        uniqueKeysWithValues: Kind.allCases.compactMap { kind in
            kind.defaultBinding.map { (kind, $0) }
        })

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

#Preview("Shortcuts: all set") {
    ShortcutSettingsView(settings: .preview())
}

#Preview("Shortcuts: scrolling shortcut set") {
    ShortcutSettingsView(
        settings: .preview(
            ShortcutSettings.previewDefaults.merging([
                .scroll: HotKeyBinding(keyCode: UInt32(kVK_ANSI_F), modifiers: [.control, .option])
            ]) { $1 }))
}

#Preview("Shortcuts: all set, Simplified Chinese") {
    ShortcutSettingsView(settings: .preview())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: one not set") {
    ShortcutSettingsView(
        settings: .preview(ShortcutSettings.previewDefaults.filter { $0.key != .window }))
}

#Preview("Shortcuts: other combinations") {
    ShortcutSettingsView(
        settings: .preview([
            .region: HotKeyBinding(keyCode: UInt32(kVK_F13), modifiers: [.command, .shift]),
            .window: HotKeyBinding(keyCode: UInt32(kVK_F14), modifiers: [.command, .shift]),
            .fullScreen: HotKeyBinding(keyCode: UInt32(kVK_F15), modifiers: [.command, .shift]),
            .scroll: HotKeyBinding(keyCode: UInt32(kVK_F16), modifiers: [.command, .shift]),
        ]))
}

#Preview("Shortcuts: recording") {
    ShortcutSettingsView(settings: .previewRecording())
}

#Preview("Shortcuts: needs a modifier") {
    let settings = ShortcutSettings.previewRecording(.window)
    settings.handle(.needsModifier)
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
    settings.registrationFailedAtLaunch(.window)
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
    settings.registrationFailedAtLaunch(.window)
    return ShortcutSettingsView(settings: settings)
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}

#Preview("Shortcuts: macOS keeps it, Simplified Chinese") {
    ShortcutSettingsView(settings: .previewSystem())
        .environment(\.locale, Locale(identifier: "zh-Hans"))
}
