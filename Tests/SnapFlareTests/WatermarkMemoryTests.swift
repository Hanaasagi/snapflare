import Foundation
import Testing

@testable import SnapFlare

@MainActor
@Suite("Watermark memory")
struct WatermarkMemoryTests {
    @Test("the watermark round-trips; a bad color or opacity is the factory value")
    func roundTrip() {
        let name = "io.github.hanaasagi.snapflare.tests.watermark.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        let memory = EditorStyleMemory(defaults: d)
        #expect(memory.watermark() == .standard)
        memory.setWatermark(WatermarkSettings(text: "内部", color: .white, opacity: 35))
        #expect(memory.watermark() == WatermarkSettings(text: "内部", color: .white, opacity: 35))
        d.set(
            ["text": "x", "color": "nope", "opacity": 500], forKey: EditorStyleMemory.watermarkKey)
        let read = memory.watermark()
        #expect(read.text == "x")
        #expect(read.color == WatermarkSettings.standard.color)
        #expect(read.opacity == WatermarkSettings.standard.opacity)
        d.removePersistentDomain(forName: name)
    }
}
