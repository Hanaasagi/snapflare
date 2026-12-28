import AppKit
import SwiftUI

/// The shared layout of the redesigned Settings window (F-009, M11.10): a titled group of rows in
/// a rounded card, a row with its label on the left and its control on the right, and the round
/// question-mark button that opens a non-modal help popover.
///
/// These draw nothing of their own beyond the card and the spacing; the pages compose them and
/// bind the controls to the existing settings state. The metrics follow the redesign spec: group
/// title 13 pt semibold, 8 pt above the card, 20 pt between groups; rows 14 pt horizontal padding,
/// at least 44 pt tall, 13 pt body; auxiliary text 12 pt secondary, a few points under the row.

/// A rounded card that holds setting rows, with a thin border and no thick shadow.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(
                Color(nsColor: .controlBackgroundColor),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

/// A group: its title (and an optional help button) above a card of rows.
struct SettingsGroup<Content: View>: View {
    let title: LocalizedStringKey
    var help: LocalizedStringKey?
    var helpExtra: LocalizedStringKey?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title, bundle: .snapflare)
                    .font(.system(size: 13, weight: .semibold))
                if let help { SettingsHelpButton(text: help, extra: helpExtra) }
                Spacer(minLength: 0)
            }
            SettingsCard(content: content)
        }
    }
}

/// One setting row: label left, control right, optional auxiliary text under it. The auxiliary
/// text wraps and never shrinks its font; the control stays aligned with the first line.
struct SettingsRow<Control: View>: View {
    let label: LocalizedStringKey
    /// Auxiliary text shown under the row. Nil when there is nothing to add.
    var help: LocalizedStringKey?
    /// Whether the auxiliary text is shown now (for conditional help). Defaults to true.
    var showsHelp: Bool = true
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label, bundle: .snapflare)
                    .font(.system(size: 13))
                Spacer(minLength: 12)
                control()
            }
            if let help, showsHelp {
                Text(help, bundle: .snapflare)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 44, alignment: .center)
    }
}

/// A divider between rows of a card, inset to the row's leading padding.
struct SettingsRowDivider: View {
    var body: some View {
        Divider().padding(.leading, 14)
    }
}

/// The round question-mark button that opens a non-modal help popover (F-009, M11.10). Clicking it
/// again, clicking outside, or pressing Esc closes the popover; it does not change the page height.
struct SettingsHelpButton: View {
    let text: LocalizedStringKey
    /// An optional second paragraph (the help popovers often have two).
    var extra: LocalizedStringKey?
    @State private var shows = false

    var body: some View {
        Button {
            shows.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("settings.help.a11y", bundle: .snapflare))
        .popover(isPresented: $shows, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text(text, bundle: .snapflare)
                if let extra { Text(extra, bundle: .snapflare) }
            }
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(width: 300, alignment: .leading)
        }
    }
}

/// A labeled help entry: a short caption with a question-mark icon that opens a non-modal help
/// popover (F-009, M11.10). Used where the redesign names the help, e.g. "Shortcuts not working?".
struct SettingsHelpLink: View {
    let label: LocalizedStringKey
    let text: LocalizedStringKey
    @State private var shows = false

    var body: some View {
        Button {
            shows.toggle()
        } label: {
            Text(label, bundle: .snapflare)
                .font(.system(size: 12))
                .foregroundStyle(Color.accentColor)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $shows, arrowEdge: .top) {
            Text(text, bundle: .snapflare)
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(width: 300, alignment: .leading)
        }
    }
}
