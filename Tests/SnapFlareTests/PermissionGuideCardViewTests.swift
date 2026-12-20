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
    private static let steps: [PermissionGuideModel.Step] = [.turnOn, .drag, .clickPlus]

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

    @Test("no card is lower than its icon and the room around it")
    func holdsTheIcon() {
        let least =
            PermissionGuideCardContent.iconSide + 2 * PermissionGuideCardContent.verticalPadding
        for locale in [Self.english, Self.chinese] {
            for version in [Self.modern, Self.afterDrag] {
                for step in Self.steps {
                    #expect(
                        size(step, version, locale).height >= least,
                        "\(step) \(version) \(locale.identifier)")
                }
            }
        }
    }

    @Test("a card that has more to say is higher: the text decides")
    func textDecides() {
        let said = PermissionGuideText.card(
            for: .turnOn, version: Self.modern, locale: Self.english)
        func card(body: String) -> PermissionGuideText.Card {
            PermissionGuideText.Card(
                title: said.title, body: body, fallback: nil, notListedLink: said.notListedLink,
                dragLabel: nil, closeLabel: said.closeLabel)
        }
        let few = PermissionGuideCardMetrics.size(step: .turnOn, card: card(body: "One line."))
        let many = PermissionGuideCardMetrics.size(
            step: .turnOn,
            card: card(body: String(repeating: "Many words, said over and over. ", count: 12)))
        #expect(many.height > few.height + 40)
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

    // MARK: The icon and the hover

    /// A picture of one flat color that the tests can find again among the pixels of a card.
    private static func solidIcon() -> NSImage {
        NSImage(size: NSSize(width: 56, height: 56), flipped: false) { rect in
            NSColor(red: 1, green: 0, blue: 1, alpha: 1).setFill()
            rect.fill()
            return true
        }
    }

    /// The view drawn at 2x, in a window that is never shown, as the pixels of a bitmap.
    private static func bitmap<V: View>(of view: V) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
                bitsPerPixel: 0)
        else { return nil }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    /// Where the pixels that satisfy `matches` are, in points from the top left; nil for none.
    private static func bounds(
        in rep: NSBitmapImageRep, where matches: (NSColor) -> Bool
    ) -> CGRect? {
        var minX = Int.max
        var minY = Int.max
        var maxX = -1
        var maxY = -1
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                    matches(color)
                else { continue }
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(
            x: CGFloat(minX) / 2, y: CGFloat(minY) / 2, width: CGFloat(maxX - minX + 1) / 2,
            height: CGFloat(maxY - minY + 1) / 2)
    }

    private static func isTheIcon(_ color: NSColor) -> Bool {
        color.redComponent > 0.8 && color.greenComponent < 0.25 && color.blueComponent > 0.8
    }

    /// How many pixels have something drawn on them.
    private static func ink(of rep: NSBitmapImageRep) -> Int {
        var count = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                if (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.04 { count += 1 }
            }
        }
        return count
    }

    @Test("every state has the icon of the app at the left, of one size and in the middle")
    func iconInEveryState() throws {
        var found: [(box: CGRect, height: CGFloat)] = []
        for locale in [Self.english, Self.chinese] {
            for (step, version) in [
                (PermissionGuideModel.Step.turnOn, Self.modern), (.drag, Self.modern),
                (.clickPlus, Self.afterDrag), (.turnOn, Self.afterDrag),
            ] {
                let card = PermissionGuideText.card(for: step, version: version, locale: locale)
                let content = PermissionGuideCardContent(
                    step: step, card: card, appURL: URL(fileURLWithPath: "/"),
                    icon: Self.solidIcon())
                let rep = try #require(Self.bitmap(of: content))
                let box = try #require(
                    Self.bounds(in: rep, where: Self.isTheIcon),
                    "\(step) \(locale.identifier) has no icon")
                found.append((box, rep.size.height))
            }
        }
        let side = PermissionGuideCardContent.iconSide
        for (box, height) in found {
            #expect(abs(box.width - side) <= 1 && abs(box.height - side) <= 1, "\(box)")
            #expect(abs(box.minX - PermissionGuideCardContent.leadingPadding) <= 1, "\(box)")
            // In the middle of the card, however high the words make it.
            #expect(abs(box.midY - height / 2) <= 1, "\(box) in a card \(height) high")
        }
    }

    /// The views of AppKit in `root`, which are what SwiftUI makes of `NSViewRepresentable`s.
    private static func views<T: NSView>(of type: T.Type, in root: NSView) -> [T] {
        var found: [T] = []
        for view in root.subviews {
            if let match = view as? T { found.append(match) }
            found += views(of: type, in: view)
        }
        return found
    }

    /// The card, laid out in a window that is never shown, so that SwiftUI makes its views.
    private static func hosted(
        step: PermissionGuideModel.Step, version: PermissionGuideVersion,
        locale: Locale = english
    ) -> NSHostingView<PermissionGuideCardContent> {
        let card = PermissionGuideText.card(for: step, version: version, locale: locale)
        let host = NSHostingView(
            rootView: PermissionGuideCardContent(
                step: step, card: card, appURL: URL(fileURLWithPath: "/"), icon: solidIcon()))
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        return host
    }

    @Test("the icon that is dragged into the list is in B, and in no other state")
    func onlyBDrags() {
        for (step, version) in [
            (PermissionGuideModel.Step.turnOn, Self.modern), (.drag, Self.modern),
            (.clickPlus, Self.afterDrag),
        ] {
            let host = Self.hosted(step: step, version: version)
            let dragged = Self.views(of: GuideDragIconView.self, in: host)
            #expect(dragged.count == (step == .drag ? 1 : 0), "\(step)")
        }
    }

    @Test("the button that closes the card is at the right, in the middle of the card")
    func closeButtonIsInTheMiddle() throws {
        for locale in [Self.english, Self.chinese] {
            for (step, version) in [
                (PermissionGuideModel.Step.turnOn, Self.modern), (.drag, Self.modern),
                (.clickPlus, Self.afterDrag), (.turnOn, Self.afterDrag),
            ] {
                let host = Self.hosted(step: step, version: version, locale: locale)
                // What hears the pointer on the card: the close button is the one farthest right.
                let areas = Self.views(of: GuideHoverView.self, in: host)
                    .map { host.convert($0.bounds, from: $0) }
                let close = try #require(areas.max { $0.maxX < $1.maxX }, "\(step) has none")
                let state = "\(step) \(locale.identifier): \(close) in \(host.bounds)"
                #expect(abs(close.midY - host.bounds.midY) <= 1, "\(state)")
                // At the right edge, with a little room: not in the middle of the card, and not
                // out of it.
                #expect(close.maxX <= host.bounds.maxX - 6, "\(state)")
                #expect(close.maxX >= host.bounds.maxX - 14, "\(state)")
            }
        }
    }

    @Test("what can be clicked or picked up has an area that hears the pointer")
    func everyControlHearsThePointer() {
        // The close button is in every state, the link is in A, and the icon that is dragged in B.
        for (step, version, count) in [
            (PermissionGuideModel.Step.turnOn, Self.modern, 2), (.drag, Self.modern, 2),
            (.clickPlus, Self.afterDrag, 1),
        ] {
            let host = Self.hosted(step: step, version: version)
            #expect(Self.views(of: GuideHoverView.self, in: host).count == count, "\(step)")
        }
    }

    @Test("a link is underlined while the pointer is on it, and not before")
    func linkUnderline() throws {
        let rest = try #require(Self.bitmap(of: GuideLinkLabel(title: "Not in the list?")))
        let hovered = try #require(
            Self.bitmap(of: GuideLinkLabel(title: "Not in the list?", isHovering: true)))
        #expect(Self.ink(of: hovered) > Self.ink(of: rest))
        // The hovered label is as large as the other: it does not move what is around it.
        #expect(hovered.size == rest.size)
    }

    @Test("the close button has a plate under it while the pointer is on it")
    func closePlate() throws {
        let rest = try #require(Self.bitmap(of: GuideCloseLabel()))
        let hovered = try #require(Self.bitmap(of: GuideCloseLabel(isHovering: true)))
        #expect(Self.ink(of: hovered) > Self.ink(of: rest) + 100)
        #expect(hovered.size == rest.size)
    }
}
