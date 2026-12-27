import Combine
import Foundation

/// Watches the app language for an AppKit control that holds strings of its own (F-009, ADR-057).
///
/// Calls `apply` with the locale now and on every change, so a control that sets a window title, a
/// tooltip or an accessibility label once keeps it current without being rebuilt. The SwiftUI
/// content needs none of this: `LanguageRoot` republishes the locale into its environment, and the
/// texts below are looked up again.
@MainActor
final class LanguageBinding {
    private var cancellable: AnyCancellable?

    /// - Parameter apply: Given the locale to speak now, and again whenever it changes.
    init(_ apply: @escaping (Locale) -> Void) {
        apply(LanguageStore.shared.snapshot.uiLocale)
        cancellable = LanguageStore.shared.$snapshot
            .map(\.uiLocale)
            .removeDuplicates()
            .sink { apply($0) }
    }
}
