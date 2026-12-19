import AppKit
import SwiftUI
import Testing

@testable import SnapFlare

@Suite("PermissionGuideCardView")
@MainActor
struct PermissionGuideCardViewTests {
    private static let english = Locale(identifier: "en")
    private static let chinese = Locale(identifier: "zh-Hans")
    private static let modern = PermissionGuideVersion(majorVersion: 26, minorVersion: 6)
    private static let afterDrag = PermissionGuideVersion(majorVersion: 27, minorVersion: 3)
    private static let steps: [PermissionGuideModel.Step] = [.turnOn, .drag, .clickPlus, .allowed]

    private func size(
        _ step: PermissionGuideModel.Step, _ version: PermissionGuideVersion, _ locale: Locale
    ) -> CGSize {
        PermissionGuideCardMetrics.size(
            step: step, card: PermissionGuideText.card(for: step, version: version, locale: locale))
    }

    // MARK: Size

    @Test("every card is 420 points wide, and as high as its text needs")
    func widthAndHeight() {
        for locale in [Self.english, Self.chinese] {
            for version in [Self.modern, Self.afterDrag] {
                for step in Self.steps {
                    let size = size(step, version, locale)
                    #expect(size.width == PermissionGuideGeometry.cardWidth)
                    // A card that is low cuts its text, and one that is high is a screen.
                    #expect(size.height > 60 && size.height < 220, "\(step): \(size)")
                }
            }
        }
    }

    @Test("English says more than Chinese, so its card is higher")
    func textDecides() {
        #expect(
            size(.turnOn, Self.modern, Self.english).height
                > size(.turnOn, Self.modern, Self.chinese).height)
    }

    @Test("the line for a deep link that did not arrive makes A higher")
    func fallbackAddsHeight() {
        #expect(
            size(.turnOn, Self.afterDrag, Self.english).height
                > size(.turnOn, Self.modern, Self.english).height)
    }

    // MARK: The outline

    @Test("the tip is on the side that faces the window")
    func tipEdges() {
        #expect(GuideCardShape.tipEdge(for: .below) == .top)
        #expect(GuideCardShape.tipEdge(for: .right) == .leading)
        #expect(GuideCardShape.tipEdge(for: .left) == .trailing)
        #expect(GuideCardShape.tipEdge(for: .inside) == nil)
    }

    @Test("the card is the window without the band of its tip")
    func bodyWithoutBand() {
        let rect = CGRect(x: 0, y: 0, width: 426, height: 128)
        let tip = PermissionGuideGeometry.tipHeight
        #expect(GuideCardShape(tip: nil).body(in: rect) == rect)
        #expect(
            GuideCardShape(tip: .top).body(in: rect)
                == CGRect(x: 0, y: tip, width: 426, height: 128 - tip))
        #expect(
            GuideCardShape(tip: .bottom).body(in: rect)
                == CGRect(x: 0, y: 0, width: 426, height: 128 - tip))
        #expect(
            GuideCardShape(tip: .leading).body(in: rect)
                == CGRect(x: tip, y: 0, width: 426 - tip, height: 128))
        #expect(
            GuideCardShape(tip: .trailing).body(in: rect)
                == CGRect(x: 0, y: 0, width: 426 - tip, height: 128))
    }

    @Test("the outline fills the window, tip included, and the tip is a point of it")
    func outline() {
        let tip = PermissionGuideGeometry.tipHeight
        let rect = CGRect(x: 0, y: 0, width: 420, height: 128 + tip)
        let top = GuideCardShape(tip: .top)
        let path = top.path(in: rect)
        #expect(path.boundingRect.integral == rect.integral)
        let body = top.body(in: rect)
        // The middle of the card, and just above its edge in the middle, which is the tip.
        #expect(path.contains(CGPoint(x: body.midX, y: body.midY)))
        #expect(path.contains(CGPoint(x: body.midX, y: body.minY - 2)))
        // Beside the tip, above the edge, is nothing.
        #expect(!path.contains(CGPoint(x: body.midX + 30, y: body.minY - 2)))
        // The corners are rounded.
        #expect(!path.contains(CGPoint(x: body.minX + 1, y: body.minY + 1)))
    }

    @Test("a card inside the window has no tip")
    func noTip() {
        let rect = CGRect(x: 0, y: 0, width: 420, height: 128)
        let path = GuideCardShape(tip: nil).path(in: rect)
        #expect(path.boundingRect.integral == rect.integral)
        #expect(!path.contains(CGPoint(x: rect.midX, y: rect.minY - 2)))
    }

    @Test("every side has its tip outside the card")
    func tipOnEverySide() {
        let tip = PermissionGuideGeometry.tipHeight
        let cases: [(Edge, CGRect, (CGRect) -> CGPoint)] = [
            (
                .top, CGRect(x: 0, y: 0, width: 420, height: 100 + tip),
                { CGPoint(x: $0.midX, y: $0.minY - 2) }
            ),
            (
                .bottom, CGRect(x: 0, y: 0, width: 420, height: 100 + tip),
                { CGPoint(x: $0.midX, y: $0.maxY + 2) }
            ),
            (
                .leading, CGRect(x: 0, y: 0, width: 420 + tip, height: 100),
                { CGPoint(x: $0.minX - 2, y: $0.midY) }
            ),
            (
                .trailing, CGRect(x: 0, y: 0, width: 420 + tip, height: 100),
                { CGPoint(x: $0.maxX + 2, y: $0.midY) }
            ),
        ]
        for (edge, rect, pointOutside) in cases {
            let shape = GuideCardShape(tip: edge)
            let path = shape.path(in: rect)
            #expect(path.contains(pointOutside(shape.body(in: rect))), "\(edge)")
            #expect(path.boundingRect.integral == rect.integral, "\(edge)")
        }
    }

    // MARK: The state

    @Test("the card is not presented until it is told, and keeps its place")
    func state() {
        let state = PermissionGuideCardState(
            step: .turnOn,
            card: PermissionGuideText.card(
                for: .turnOn, version: Self.modern, locale: Self.english),
            placement: .right, appURL: URL(fileURLWithPath: "/"), icon: NSImage())
        #expect(!state.isPresented)
        #expect(state.placement == .right)
        #expect(state.step == .turnOn)
    }

    @Test("the card draws in every state and in every place")
    func draws() {
        for step in Self.steps {
            for placement in [
                PermissionGuideGeometry.Placement.below, .right, .left, .inside,
            ] {
                let card = PermissionGuideText.card(
                    for: step, version: Self.modern, locale: Self.english)
                let state = PermissionGuideCardState(
                    step: step, card: card, placement: placement,
                    appURL: URL(fileURLWithPath: "/"), icon: NSImage())
                state.isPresented = true
                let host = NSHostingView(rootView: PermissionGuideCardView(state: state))
                #expect(
                    host.fittingSize.width >= PermissionGuideGeometry.cardWidth,
                    "\(step) \(placement)")
                #expect(host.fittingSize.height > 60, "\(step) \(placement)")
            }
        }
    }

    @Test("the size that is measured is the size the card draws at, tip aside")
    func measuredIsDrawn() {
        let card = PermissionGuideText.card(
            for: .turnOn, version: Self.modern, locale: Self.english)
        let measured = PermissionGuideCardMetrics.size(step: .turnOn, card: card)
        let state = PermissionGuideCardState(
            step: .turnOn, card: card, placement: .inside, appURL: URL(fileURLWithPath: "/"),
            icon: NSImage())
        let host = NSHostingView(rootView: PermissionGuideCardView(state: state))
        #expect(host.fittingSize.height == measured.height)
        #expect(host.fittingSize.width == measured.width)
    }
}
