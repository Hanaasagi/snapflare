import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

@MainActor
@Suite("Smart mosaic card")
struct SmartMosaicCardTests {
    private let english = Locale(identifier: "en_US")
    private let chinese = Locale(identifier: "zh_Hans_CN")

    @Test("the card asks the language of the locale, not the language of the process")
    func localization() {
        #expect(
            Bundle.snapflare(matching: chinese).localizedString(
                forKey: "smart.preset.off", value: nil, table: nil) == "关闭")
        #expect(
            Bundle.snapflare(matching: chinese).localizedString(
                forKey: "smart.preset.standard", value: nil, table: nil) == "标准")
        #expect(
            Bundle.snapflare(matching: english).localizedString(
                forKey: "smart.preset.off", value: nil, table: nil) == "Off")
        #expect(
            Bundle.snapflare(matching: english).localizedString(
                forKey: "smart.preset.standard", value: nil, table: nil) == "Standard")
        #expect(
            Bundle.snapflare(matching: chinese).localizedString(
                forKey: "smart.category.secret", value: nil, table: nil) == "密钥与令牌")
        #expect(
            Bundle.snapflare(matching: english).localizedString(
                forKey: "smart.category.secret", value: nil, table: nil) == "Secrets")
    }

    private func width(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular) -> CGFloat {
        NSAttributedString(
            string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]
        ).size().width
    }

    @Test("every category name fits its cell in both languages, with room for the count")
    func categoryNamesFit() {
        let cell = (SmartMosaicCard.width - 24 - 8) / 2
        let budget = cell - 16 - 6 - 4 - 14
        for category in SmartMosaicModel.categoryOrder {
            let key = "smart.category.\(category.rawValue)"
            for locale in [english, chinese] {
                let text = Bundle.snapflare(matching: locale).localizedString(
                    forKey: key, value: nil, table: nil)
                #expect(width(text, size: 12) <= budget, "\(text) in \(locale.identifier)")
            }
        }
    }

    @Test("the lever knob grows for a longer English word, and stays within a segment and a half")
    func leverKnobFits() {
        let segment = (SmartMosaicCard.width - 24) / 4
        for preset in SmartPreset.allCases {
            let key = "smart.preset.\(preset.rawValue)"
            for locale in [english, chinese] {
                let text = Bundle.snapflare(matching: locale).localizedString(
                    forKey: key, value: nil, table: nil)
                let knob = max(segment + 10, ceil(width(text, size: 12, weight: .semibold)) + 29)
                #expect(knob <= segment * 1.4, "\(text) in \(locale.identifier)")
            }
        }
    }

    @Test("the lever knob never covers the neighbouring preset's name, in either language")
    func leverKnobDoesNotCoverNeighbour() {
        let segment = (SmartMosaicCard.width - 24) / 4
        let presets = SmartPreset.allCases
        for locale in [english, chinese] {
            func name(_ preset: SmartPreset) -> String {
                Bundle.snapflare(matching: locale).localizedString(
                    forKey: "smart.preset.\(preset.rawValue)", value: nil, table: nil)
            }
            func knob(_ preset: SmartPreset) -> CGFloat {
                max(segment + 10, ceil(width(name(preset), size: 12, weight: .semibold)) + 29)
            }
            for (i, preset) in presets.enumerated() {
                for j in [i - 1, i + 1] where presets.indices.contains(j) {
                    let neighbour = presets[j]
                    #expect(
                        knob(preset) / 2 + width(name(neighbour), size: 12) / 2 <= segment,
                        "\(name(preset)) knob covers \(name(neighbour)) in \(locale.identifier)")
                }
            }
        }
    }

    @Test("the card is the design width in both languages, compact and expanded")
    func cardWidth() {
        for locale in [english, chinese] {
            for preset in [SmartPreset.standard, SmartPreset.custom] {
                let state = EditorState(
                    imageSize: CGSize(width: 400, height: 300),
                    viewport: CGSize(width: 400, height: 300))
                let auto = AutoMosaic(state: state, detect: { [] })
                state.initializeSmart(
                    SmartMosaicSettings(preset: preset, custom: [.secret], excluded: []))
                auto.openCard()
                let host = NSHostingView(
                    rootView: SmartMosaicCard(auto: auto, state: state)
                        .environment(\.locale, locale))
                host.layoutSubtreeIfNeeded()
                #expect(host.fittingSize.width == SmartMosaicCard.width)
            }
        }
    }
    @Test("the off card is the tool card's height; an open card keeps one height across detection")
    func heights() {
        let state = EditorState(
            imageSize: CGSize(width: 400, height: 300), viewport: CGSize(width: 400, height: 300))
        let auto = AutoMosaic(state: state, detect: { [] })
        state.initializeSmart(SmartMosaicSettings(preset: .standard, custom: nil, excluded: []))
        state.setSmartTargets([
            SmartTarget(
                id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20), categories: [.secret])
        ])
        auto.openCard()
        let smart = NSHostingView(
            rootView: SmartMosaicCard(auto: auto, state: state)
                .environment(\.locale, english))
        smart.layoutSubtreeIfNeeded()
        let done = smart.fittingSize.height
        #expect(done == SmartMosaicCardGeometry.size(preset: .standard, hasFooter: true).height)
        // Detecting again must not change the height: a height change when detection finishes
        // would move the card for a frame (the flicker).
        auto.start()
        smart.layoutSubtreeIfNeeded()
        #expect(smart.fittingSize.height == done)
        // Off is the compact card, the tool card's height.
        _ = state.selectSmartPreset(.off, customFallback: [])
        smart.layoutSubtreeIfNeeded()
        state.selectTool(.rectangle)
        let tool = NSHostingView(
            rootView: AttributeLayerCard(state: state).environment(\.locale, english))
        tool.layoutSubtreeIfNeeded()
        #expect(smart.fittingSize.height == tool.fittingSize.height)
        #expect(smart.fittingSize.height == AttributeLayerGeometry.layerHeight)
    }

    @Test("the view lays out to exactly the geometry the controllers place with, in every state")
    func viewHonorsGeometry() {
        let scenarios: [(targets: [SmartTarget], custom: Set<SensitiveCategory>?)] = [
            ([], nil),
            (
                [
                    SmartTarget(
                        id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20),
                        categories: [.secret])
                ], nil
            ),
            (
                [
                    SmartTarget(
                        id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20),
                        categories: [.name])
                ], nil
            ),
            (
                [
                    SmartTarget(
                        id: 1, rect: CGRect(x: 10, y: 10, width: 80, height: 20),
                        categories: [.secret])
                ], []
            ),
        ]
        for preset in SmartPreset.allCases {
            for scenario in scenarios {
                let state = EditorState(
                    imageSize: CGSize(width: 400, height: 300),
                    viewport: CGSize(width: 400, height: 300))
                let auto = AutoMosaic(state: state, detect: { [] })
                state.initializeSmart(
                    SmartMosaicSettings(preset: preset, custom: scenario.custom, excluded: []))
                state.setSmartTargets(scenario.targets)
                auto.openCard()
                let host = NSHostingView(
                    rootView: SmartMosaicCard(auto: auto, state: state)
                        .environment(\.locale, english))
                host.layoutSubtreeIfNeeded()
                let expected = SmartMosaicCardGeometry.size(
                    preset: preset,
                    hasFooter: SmartMosaicCardGeometry.hasFooter(
                        preset: preset, isDetecting: auto.isDetecting, didFail: auto.didFail,
                        targets: state.smartTargets, settings: state.smartSettings))
                #expect(
                    host.fittingSize.width == expected.width, "\(preset) \(scenario.targets.count)")
                #expect(
                    host.fittingSize.height == expected.height,
                    "\(preset) \(scenario.targets.count)")
            }
        }
    }

}
