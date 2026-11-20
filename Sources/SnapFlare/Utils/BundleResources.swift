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
}
