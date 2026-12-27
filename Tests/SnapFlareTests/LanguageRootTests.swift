import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

/// The mechanism the runtime language switch rests on (F-009, ADR-057): a SwiftUI tree hosted in
/// AppKit speaks the language the store has, and changes it in place when the store publishes a
/// new one — the same window, the same root view, no rebuild.
@MainActor
@Suite("Language root")
struct LanguageRootTests {
    private func root(_ store: LanguageStore) -> some View {
        LanguageRoot(store: store) {
            Text("settings.tab.general", bundle: .snapflare)
                .font(.title)
                .frame(width: 200, height: 40)
        }
    }

    private func host(_ store: LanguageStore) -> NSHostingView<some View> {
        let host = NSHostingView(rootView: root(store))
        host.appearance = NSAppearance(named: .aqua)
        host.frame = NSRect(x: 0, y: 0, width: 200, height: 40)
        host.layoutSubtreeIfNeeded()
        return host
    }

    private func bitmap(of host: NSView) -> RenderedImage? {
        host.layoutSubtreeIfNeeded()
        let bounds = host.bounds
        guard let rep = host.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        host.cacheDisplay(in: bounds, to: rep)
        return rep.cgImage.map { RenderedImage($0) }
    }

    @Test("the hosted tree speaks the locale of the store")
    func speaksTheStoreLocale() throws {
        let english = try #require(bitmap(of: host(.preview(.english))))
        let chinese = try #require(bitmap(of: host(.preview(.simplifiedChinese))))
        let frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        #expect(english.differences(from: chinese, in: frame) > 50)
    }

    @Test("a published change re-renders the hosted tree in place, both ways")
    func changeReRendersInPlace() throws {
        let store = LanguageStore.preview(.english)
        let live = host(store)
        let before = try #require(bitmap(of: live))

        store.select(.simplifiedChinese)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let after = try #require(bitmap(of: live))

        let reference = try #require(bitmap(of: host(.preview(.simplifiedChinese))))
        let frame = CGRect(x: 0, y: 0, width: 200, height: 40)
        #expect(after.differences(from: before, in: frame) > 50, "the tree did not re-render")
        #expect(after.differences(from: reference, in: frame) < 30, "not the Chinese words")

        store.select(.english)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let back = try #require(bitmap(of: live))
        #expect(back.differences(from: before, in: frame) < 30, "did not return to English")
    }
}
