import Foundation
import Testing

@testable import SnapFlare

struct ScrollTextTests {
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")
    private static let locales = [english, chinese]

    private static let everyPhase: [ScrollPhase] = [
        .ready, .capturing, .lostTrack(.tooFast), .lostTrack(.unclear), .paused, .nearLimit,
        .atLimit, .finishing,
    ]

    private func status(
        _ phase: ScrollPhase, height: Int = 3_420, in locale: Locale
    ) -> ScrollText.Status {
        ScrollText.status(for: ScrollDisplay(phase: phase, height: height), locale: locale)
    }

    // MARK: The bar

    @Test("every phase has a title and a detail, in both languages, and not a bare key")
    func everyPhaseSpeaks() {
        for locale in Self.locales {
            for phase in Self.everyPhase {
                let status = status(phase, in: locale)
                #expect(!status.title.isEmpty, "\(phase) in \(locale.identifier)")
                #expect(!status.detail.isEmpty, "\(phase) in \(locale.identifier)")
                #expect(!status.title.hasPrefix("scroll."), "\(phase) in \(locale.identifier)")
                #expect(!status.detail.hasPrefix("scroll."), "\(phase) in \(locale.identifier)")
            }
        }
    }

    @Test("the title of a capture in progress says how tall the picture is so far")
    func capturingHeight() {
        #expect(status(.capturing, in: Self.english).title == "Captured 3,420 px")
        #expect(status(.capturing, in: Self.chinese).title == "已截取 3,420 px")
        #expect(
            status(.capturing, height: 30_000, in: Self.english).title == "Captured 30,000 px")
    }

    @Test("the number follows the locale, whichever language the text is in")
    func numberFollowsLocale() {
        let german = status(.capturing, height: 30_000, in: Locale(identifier: "de"))
        // There is no German text: the English one is used, with the number a German reads.
        #expect(german.title == "Captured 30.000 px")
    }

    @Test("the other phases do not depend on the height")
    func otherPhasesIgnoreTheHeight() {
        for locale in Self.locales {
            for phase in Self.everyPhase where phase != .capturing {
                #expect(
                    status(phase, height: 100, in: locale)
                        == status(phase, height: 29_000, in: locale))
            }
        }
    }

    @Test("no two phases have the same title, so each change of phase can be seen")
    func titlesDiffer() {
        for locale in Self.locales {
            let titles = Self.everyPhase.map { status($0, in: locale).title }
            #expect(Set(titles).count == titles.count, "\(locale.identifier): \(titles)")
        }
    }

    @Test("the two kinds of lost track give different advice")
    func lostTrackAdvice() {
        for locale in Self.locales {
            let tooFast = status(.lostTrack(.tooFast), in: locale)
            let unclear = status(.lostTrack(.unclear), in: locale)
            #expect(tooFast.title != unclear.title)
            #expect(tooFast.detail != unclear.detail)
        }
    }

    /// The words of `text` that say which way to scroll, or which end of the page to go to.
    private func directions(in text: String, locale: Locale) -> [String] {
        if locale == Self.english {
            let words = text.lowercased().split { !$0.isLetter }.map(String.init)
            return ["up", "down", "top", "bottom"].filter(words.contains)
        }
        return ["向上", "向下", "到顶", "到底"].filter(text.contains)
    }

    @Test("the texts do not say which way to scroll, but the first, which says it is either")
    func noDirection() {
        for locale in Self.locales {
            for phase in Self.everyPhase {
                let status = status(phase, in: locale)
                let named = directions(in: status.title + " " + status.detail, locale: locale)
                if phase == .ready {
                    #expect(named.count == 2, "\(phase) in \(locale.identifier): \(named)")
                } else {
                    #expect(named.isEmpty, "\(phase) in \(locale.identifier): \(named)")
                }
            }
        }
    }

    @Test("a title and a detail fit a line of the bar")
    func linesFit() {
        // Counted in characters: what the bar is 480 points wide for, with its buttons.
        let limits: [(locale: Locale, title: Int, detail: Int)] = [
            (Self.english, 28, 40), (Self.chinese, 14, 20),
        ]
        for limit in limits {
            for phase in Self.everyPhase {
                let status = status(phase, height: 30_000, in: limit.locale)
                #expect(
                    status.title.count <= limit.title,
                    "\(status.title) in \(limit.locale.identifier)")
                #expect(
                    status.detail.count <= limit.detail,
                    "\(status.detail) in \(limit.locale.identifier)")
            }
        }
    }

    @Test("a detail that asks the user to click Done uses the name of the button")
    func detailsNameTheButton() {
        let asking: [ScrollPhase] = [
            .ready, .capturing, .lostTrack(.unclear), .paused, .nearLimit, .atLimit,
        ]
        for locale in Self.locales {
            let done = ScrollText.title(of: .done, locale: locale)
            for phase in asking {
                #expect(
                    status(phase, in: locale).detail.contains(done),
                    "\(phase) in \(locale.identifier)")
            }
        }
    }

    // MARK: The buttons

    @Test("the buttons are called as the interface calls such things")
    func buttonTitles() {
        let english = Self.english
        let chinese = Self.chinese
        #expect(ScrollText.title(of: .reselect, locale: english) == "Reselect")
        #expect(ScrollText.title(of: .cancel, locale: english) == "Cancel")
        #expect(ScrollText.title(of: .done, locale: english) == "Done")
        #expect(ScrollText.title(of: .reselect, locale: chinese) == "重选")
        #expect(ScrollText.title(of: .cancel, locale: chinese) == "取消")
        #expect(ScrollText.title(of: .done, locale: chinese) == "完成")
    }

    @Test("each button has a tooltip, and the one of Cancel names the key that does the same")
    func buttonHelp() {
        for locale in Self.locales {
            for button in ScrollBarGeometry.Button.allCases {
                let help = ScrollText.help(for: button, locale: locale)
                #expect(!help.isEmpty && !help.hasPrefix("scroll."))
            }
            #expect(ScrollText.help(for: .cancel, locale: locale).contains("Esc"))
        }
    }

    @Test("the bar has a name for VoiceOver")
    func barLabel() {
        #expect(ScrollText.barLabel(locale: Self.english) == "Scrolling capture")
        #expect(ScrollText.barLabel(locale: Self.chinese) == "滚动截图")
    }

    // MARK: Every string of the milestone

    @Test("every string the scrolling capture adds is in the catalog, in both languages")
    func everyKeyIsTranslated() {
        let keys = [
            "scroll.bar.ready.title", "scroll.bar.ready.detail", "scroll.bar.capturing.title",
            "scroll.bar.capturing.detail", "scroll.bar.tooFast.title", "scroll.bar.tooFast.detail",
            "scroll.bar.unclear.title", "scroll.bar.unclear.detail", "scroll.bar.paused.title",
            "scroll.bar.paused.detail", "scroll.bar.nearLimit.title",
            "scroll.bar.nearLimit.detail", "scroll.bar.atLimit.title", "scroll.bar.atLimit.detail",
            "scroll.bar.finishing.title", "scroll.bar.finishing.detail", "scroll.bar.reselect",
            "scroll.bar.reselect.help", "scroll.bar.cancel", "scroll.bar.cancel.help",
            "scroll.bar.done", "scroll.bar.done.help", "scroll.bar.accessibilityLabel",
            "selection.scrollHint.title", "selection.scrollHint.detail",
            "alert.scrollFailed.title", "alert.scrollFailed.displayChanged",
            "alert.scrollFailed.areaUnusable", "alert.scrollFailed.captureFailing",
            "settings.shortcuts.scroll.label",
            "settings.shortcuts.recorder.accessibilityLabel.scroll",
        ]
        for key in keys {
            let english = RecentsText.string(key, locale: Self.english)
            let chinese = RecentsText.string(key, locale: Self.chinese)
            #expect(english != key && !english.isEmpty, "\(key) in English")
            #expect(chinese != key && !chinese.isEmpty, "\(key) in Chinese")
            #expect(english != chinese, "\(key) is the same in both languages")
        }
    }
}
