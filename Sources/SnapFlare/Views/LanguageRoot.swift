import SwiftUI

/// Sets the locale of a SwiftUI tree from the app's language, and keeps it set (F-009, ADR-057).
///
/// Every independent root — a window's content, a panel hosted in AppKit — is wrapped in this, so
/// the whole tree speaks the language the store has now. The store is observed here, at the root: a
/// change republishes the locale into the environment, and the texts below are looked up again. The
/// business models are untouched; only the locale changes, so nothing loses its state.
struct LanguageRoot<Content: View>: View {
    @ObservedObject var store: LanguageStore
    let content: Content

    init(store: LanguageStore = .shared, @ViewBuilder content: () -> Content) {
        self.store = store
        self.content = content()
    }

    var body: some View {
        content.environment(\.locale, store.snapshot.uiLocale)
    }
}
