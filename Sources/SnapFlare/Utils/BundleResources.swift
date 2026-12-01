import Foundation

extension Bundle {
    /// The SwiftPM resource bundle that holds SnapFlare's localized strings.
    ///
    /// Inside a packaged `.app` the bundle lives in `Contents/Resources`; the synthesized
    /// `Bundle.module` accessor only looks next to the app bundle, which is not a valid place for
    /// signed content. Under `swift run` the bundle sits next to the executable, and under
    /// `swift test` neither location exists, so the last resort is `Bundle.module`.
    static let snapflare: Bundle = {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("SnapFlare_SnapFlare.bundle"),
            let bundle = Bundle(url: url)
        {
            return bundle
        }
        return Bundle.module
    }()

    /// The bundle of the language of the app that fits `locale` best, English when none does.
    ///
    /// The app's own bundle chooses its language from the system's, whatever locale a view is
    /// given. A text that a view puts together asks this bundle instead, so that a preview in
    /// Chinese, or a test, gets the words of the locale it passes.
    static func snapflare(matching locale: Locale) -> Bundle {
        let bundle = Bundle.snapflare
        let language = Bundle.preferredLocalizations(
            from: bundle.localizations, forPreferences: [locale.identifier(.bcp47), "en"]
        ).first
        return
            language
            .flatMap { bundle.path(forResource: $0, ofType: "lproj") }
            .flatMap { Bundle(path: $0) } ?? bundle
    }
}
