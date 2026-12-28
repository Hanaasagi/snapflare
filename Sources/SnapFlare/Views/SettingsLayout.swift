import AppKit
import SwiftUI

/// The shared layout of the redesigned Settings window (F-009, M11.10 v2): a titled group of rows
/// in a rounded card, a row with its label on the left and its control on the right, and the round
/// question-mark button that opens a non-modal help popover.
///
/// The right-hand content uses the macOS grouped two-tone: a light gray page background with white
/// cards (dark: a darker page with lighter cards), thin 0.5 pt borders and dividers. On macOS 26
/// `windowBackgroundColor` and `controlBackgroundColor` are both white, so the two tones are defined
/// here rather than taken from those semantic colors.

extension Color {
    /// The page background behind the cards (light gray / dark gray).
    static let settingsPage = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 0.12, alpha: 1)
                : NSColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1)
        })
    /// The card background (white / lighter dark gray).
    static let settingsCard = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 0.17, alpha: 1) : .white
        })
}

/// A rounded card that holds setting rows, with a thin border and no thick shadow.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(
                Color.settingsCard,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }
}

/// A group: its title (and an optional help button) above a card of rows. The title font is set per
/// page (the redesign uses a larger bold title than the standard form section header).
struct SettingsGroup<Content: View>: View {
    let title: LocalizedStringKey
    var help: LocalizedStringKey?
    var helpExtra: LocalizedStringKey?
    var helpNote: LocalizedStringKey? = nil
    var titleFont: Font = .system(size: 13, weight: .semibold)
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title, bundle: .snapflare).font(titleFont)
                if let help { SettingsHelpButton(text: help, extra: helpExtra, note: helpNote) }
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
    var help: LocalizedStringKey?
    var showsHelp: Bool = true
    /// When set, tapping the main label runs this (a switch row toggles from its label too). The
    /// auxiliary text below never triggers it, and the control keeps its own independent hit area.
    var labelAction: (() -> Void)? = nil
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                labelView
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
        .padding(.vertical, 9)
        .frame(minHeight: 42, alignment: .center)
    }

    @ViewBuilder private var labelView: some View {
        let text = Text(label, bundle: .snapflare).font(.system(size: 13))
        if let labelAction {
            text.contentShape(Rectangle()).onTapGesture(perform: labelAction)
        } else {
            text
        }
    }
}

/// A divider between rows of a card, inset to the row's padding on both sides, hairline thin.
struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(height: 0.5)
            .padding(.horizontal, 14)
    }
}

/// The round question-mark button that opens a non-modal help popover (F-009, M11.10). Clicking it
/// again, clicking outside, or pressing Esc closes the popover; it does not change the page height.
struct SettingsHelpButton: View {
    let text: LocalizedStringKey
    var extra: LocalizedStringKey?
    var note: LocalizedStringKey? = nil
    @State private var shows = false

    var body: some View {
        Button {
            shows.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("settings.help.a11y", bundle: .snapflare))
        .popover(isPresented: $shows, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                if let note { Text(note, bundle: .snapflare) }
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

/// A labeled help entry: a short caption that opens a non-modal help popover (F-009, M11.10). Used
/// where the redesign names the help, e.g. "Shortcuts not working?".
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
