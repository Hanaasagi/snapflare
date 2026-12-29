import Carbon.HIToolbox
import SwiftUI

/// The Shortcuts page of the redesigned Settings (F-009, F-013, M11.10): one card with the five
/// actions, each a name, a recorder and a per-row Restore Default icon that only shows when the
/// binding differs from the default. The region capture's standing hint spans its row; the
/// troubleshooting note moved into a help popover under the card.
///
/// While a row records, an inline hint (Esc to cancel, ⌫ to clear) sits beside its recorder. When a
/// long name in some language leaves no room for it inline, the hint moves to the foot of the card
/// instead, so no name wraps and no row changes height.
///
/// Recording, clearing, the conflict notices and retry keep the existing behavior
/// (`ShortcutSettings`); the redesign only changes the layout.
struct ShortcutsPage: View {
    @ObservedObject var settings: ShortcutSettings
    var names: KeyNames = .live
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set by the recording row when its hint cannot fit inline and belongs at the foot instead.
    @State private var showsBottomHint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                ForEach(Array(HotKeyAction.allCases.enumerated()), id: \.element) { index, kind in
                    if index > 0 { SettingsRowDivider() }
                    ShortcutRow(settings: settings, kind: kind, names: names)
                }
            }
            // The troubleshooting note, and — when a row had no room for its inline hint — the
            // recording hint, sharing the same band at the foot of the card.
            HStack(spacing: 12) {
                SettingsHelpLink(
                    label: "settings.shortcuts.troubleshoot.link",
                    text: "settings.shortcuts.troubleshoot")
                Spacer(minLength: 0)
                if showsBottomHint, let kind = settings.recording {
                    RecordingHint(showsClear: settings.binding(for: kind) != nil)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: showsBottomHint)
        }
        .onPreferenceChange(BottomRecordingHintKey.self) { showsBottomHint = $0 }
        // Leaving the page lets go of the keyboard, and the notice has been read.
        .onDisappear {
            settings.cancelRecording()
            settings.clearNotice()
        }
    }
}

/// One action: its name, its recorder and the Restore Default icon (or an empty 28 pt slot), and
/// what there is to say under it: the standing hint, the notice, the warning that its shortcut is
/// not in effect. While recording, the inline hint sits beside the recorder when it fits.
private struct ShortcutRow: View {
    @ObservedObject var settings: ShortcutSettings
    let kind: HotKeyAction
    let names: KeyNames
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Measured each layout: the width the row's content has, and the width the inline hint needs
    /// beside the full single-line name and the fixed controls. The hint stays inline only if it
    /// fits; otherwise it goes to the foot of the card (reported up to `ShortcutsPage`).
    @State private var availableWidth: CGFloat = 0
    @State private var inlineIdealWidth: CGFloat = 0
    @State private var resetHover = false

    private static let hSpacing: CGFloat = 12
    private static let minSpacer: CGFloat = 8
    private static let resetSlot: CGFloat = 28

    private var isRecording: Bool { settings.isRecording(kind) }
    private var showsClear: Bool { settings.binding(for: kind) != nil }
    private var measured: Bool { availableWidth > 0 && inlineIdealWidth > 0 }
    private var placement: RecordingHintPlacement {
        RecordingHintPlacement.decide(available: availableWidth, inlineIdeal: inlineIdealWidth)
    }
    private var hintFitsInline: Bool { measured && placement == .inline }
    private var needsBottomHint: Bool { isRecording && measured && placement == .foot }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Self.hSpacing) {
                Text(SettingsText.actionName(for: kind, locale: locale))
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: Self.minSpacer)
                if isRecording && hintFitsInline {
                    RecordingHint(showsClear: showsClear)
                        .transition(.opacity)
                }
                ShortcutRecorderView(settings: settings, kind: kind, names: names)
                    .frame(width: RecorderField.size.width, height: RecorderField.size.height)
                resetPlaceholder
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: isRecording)
            .background(rowWidthReader)

            if let detail = SettingsText.detail(for: kind, locale: locale) {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
        .padding(.vertical, 8)
        .frame(minHeight: 42, alignment: .center)
        .background(inlineIdealProbe)
        .onPreferenceChange(RowWidthKey.self) { availableWidth = $0 }
        .onPreferenceChange(InlineIdealKey.self) { inlineIdealWidth = $0 }
        .preference(key: BottomRecordingHintKey.self, value: needsBottomHint)
    }

    /// Reads the width the row's content actually has (the card minus the row's horizontal padding).
    private var rowWidthReader: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: RowWidthKey.self, value: proxy.size.width)
        }
    }

    /// A hidden mirror of the row at its tightest: the full single-line name, the hint, the fixed
    /// recorder and reset slot, and the smallest spacer. Its ideal width is what the inline hint
    /// needs; comparing it with the real width decides inline versus the foot of the card. It uses
    /// the same fonts and spacing as the real row, so the two widths agree exactly.
    private var inlineIdealProbe: some View {
        HStack(spacing: Self.hSpacing) {
            Text(SettingsText.actionName(for: kind, locale: locale))
                .font(.system(size: 13))
                .lineLimit(1)
                .fixedSize()
            Color.clear.frame(width: Self.minSpacer, height: 1)
            RecordingHint(showsClear: showsClear)
            Color.clear.frame(width: RecorderField.size.width, height: RecorderField.size.height)
            Color.clear.frame(width: Self.resetSlot, height: Self.resetSlot)
        }
        .fixedSize(horizontal: true, vertical: false)
        .hidden()
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: InlineIdealKey.self, value: proxy.size.width)
            })
    }

    /// A fixed-width slot always reserved for the Restore Default icon, so the recorder never moves
    /// horizontally when the button shows or hides. Empty, it is not clickable, focusable or an
    /// accessibility element. Only the recording row hides its button; other rows keep theirs.
    private var resetPlaceholder: some View {
        ZStack {
            if settings.canReset(kind), !isRecording {
                resetButton
            }
        }
        .frame(width: Self.resetSlot, height: Self.resetSlot)
    }

    /// The Restore Default icon, shown when the binding differs from the default and not recording.
    private var resetButton: some View {
        Button {
            settings.resetToDefault(kind)
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 14))
                .foregroundStyle(resetHover ? Color.primary : Color.secondary)
                .frame(width: 24, height: 24)
                .background(
                    resetHover ? Color.secondary.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(Rectangle())
                .onHover { resetHover = $0 }
        }
        .buttonStyle(.borderless)
        .help(Text("settings.shortcuts.reset", bundle: .snapflare))
        .accessibilityLabel(Text(SettingsText.resetA11y(for: kind, locale: locale)))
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

/// The width a shortcut row's content has, reported up so the row can place its recording hint.
private struct RowWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// The ideal width of a row's inline layout (name + hint + controls), from its hidden mirror.
private struct InlineIdealKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Whether the recording row needs its hint at the foot of the card rather than inline.
private struct BottomRecordingHintKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// Where a recording row's hint goes: inline beside the recorder when the full single-line name,
/// the hint and the fixed controls fit the row's width, otherwise to the foot of the card. Pure, so
/// the choice can be checked without laying a window out (F-009, M11.10).
enum RecordingHintPlacement: Equatable {
    case inline
    case foot

    static func decide(available: CGFloat, inlineIdeal: CGFloat) -> RecordingHintPlacement {
        inlineIdeal <= available ? .inline : .foot
    }
}

/// The inline recording hint shown next to the recorder while a row records: small flat key caps
/// for Esc (and ⌫ when there is a binding to clear) with secondary captions. It is an operation
/// note, not a control; it sits inline so the row height never changes.
private struct RecordingHint: View {
    let showsClear: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                HintCap(text: "Esc")
                Text("settings.shortcuts.hint.cancel", bundle: .snapflare)
            }
            if showsClear {
                HStack(spacing: 3) {
                    HintCap(text: "⌫")
                    Text("settings.shortcuts.hint.clear", bundle: .snapflare)
                }
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize()
    }
}

/// A small flat key cap for the recording hint: lighter fill and tighter than the recorder's caps,
/// no shadow.
private struct HintCap: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 10))
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .background(
                Color.secondary.opacity(0.15),
                in: RoundedRectangle(cornerRadius: 3, style: .continuous))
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
    ShortcutsPage(settings: .preview(ShortcutSettings.previewFunctionKeys)).padding(24).frame(
        width: 516)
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
