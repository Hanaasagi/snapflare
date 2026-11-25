import AppKit

/// A made-up page of writing, for the previews of the pen and the mosaic (F-005): a mosaic is
/// only seen at work on something that is there to be seen, and on fine print as much as on a
/// large title, so the page has lines of small text, a title and a chart. Nothing here comes from
/// the screen.
@MainActor
enum PreviewPage {
    /// The page is 800 × 500 points; these are where its parts are, in points of that image.
    static let width: CGFloat = 800
    static let height: CGFloat = 500
    /// The line of text with the number `index`, counted from the first line under the title: the
    /// y of its middle.
    static func lineMiddle(_ index: Int) -> CGFloat { 106 + 30 * CGFloat(index) }
    /// The chart, to the right of the text.
    static let chart = CGRect(x: 470, y: 100, width: 300, height: 340)

    private static let title = "Quarterly report"
    private static let lines = [
        "Account holder: Alex Morgan, alex.morgan@example.com",
        "Account 4417 1234 5678 9010, balance $12,480.55",
        "Transfer to Riverside Dental, ref. 20260918-0042",
        "Payroll deposit from Northwind Traders, $3,240.00",
        "Phone 555 0142 7788, delivery on Tuesday morning",
        "Passphrase for the shared drive: maple-orbit-seven",
        "Invoice 3381 is overdue by nine days, please pay",
        "Meeting with the board moved to 14:30 in room B",
        "Card ending 9010, expires 04/29, billing postcode 94110",
        "Salary review notes: raise of 4.5% pending approval",
        "Contact the landlord about the lease before Friday",
        "Total for the quarter: $48,913.20 after tax",
    ]
    /// The bars of the chart: the height as a part of the chart's, and the color.
    private static let bars: [(part: CGFloat, red: CGFloat, green: CGFloat, blue: CGFloat)] = [
        (0.45, 0.25, 0.5, 0.9), (0.75, 0.95, 0.6, 0.15), (0.6, 0.2, 0.7, 0.4),
        (0.95, 0.65, 0.35, 0.85), (0.35, 0.9, 0.3, 0.3), (0.8, 0.2, 0.65, 0.75),
    ]

    /// The page as a screenshot of `scale` pixels to the point. A blank page has the band and the
    /// stripe and nothing else, for the previews of the text, which has to be read on it.
    static func shot(scale: CGFloat = 1, blank: Bool = false) -> Shot {
        let pixelWidth = Int(width * scale)
        let pixelHeight = Int(height * scale)
        let context = CGContext(
            data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Points, with the origin at the bottom left, which is what AppKit draws text in.
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.96, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // A band behind the title, and a stripe down the side.
        context.setFillColor(CGColor(red: 0.86, green: 0.9, blue: 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: height - 62, width: width, height: 62))
        context.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.85, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 10, height: height))
        if !blank { drawChart(in: context) }

        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        defer { NSGraphicsContext.current = previous }

        if !blank {
            draw(title, size: 26, weight: .bold, x: 40, middle: 31)
            for (index, line) in lines.enumerated() {
                draw(line, size: 13, weight: .regular, x: 40, middle: lineMiddle(index))
            }
        }
        return Shot(image: context.makeImage()!, scale: scale)
    }

    /// Bars standing on a line, side by side, each striped so that a mosaic over it shows where
    /// it is: the stripes are what it wipes out.
    private static func drawChart(in context: CGContext) {
        let base = height - chart.maxY
        let slot = chart.width / CGFloat(bars.count)
        for (index, bar) in bars.enumerated() {
            let rect = CGRect(
                x: chart.minX + slot * CGFloat(index) + slot * 0.12, y: base,
                width: slot * 0.76, height: chart.height * bar.part)
            context.setFillColor(CGColor(red: bar.red, green: bar.green, blue: bar.blue, alpha: 1))
            context.fill(rect)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.5))
            for y in stride(from: rect.minY + 3, to: rect.maxY - 2, by: 7) {
                context.fill(CGRect(x: rect.minX, y: y, width: rect.width, height: 2))
            }
        }
        context.setFillColor(CGColor(red: 0.2, green: 0.2, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: chart.minX, y: base - 2, width: chart.width, height: 2))
    }

    /// `text` with its left edge at `x` and its middle at `middle`, which is measured from the top
    /// of the page.
    private static func draw(
        _ text: String, size: CGFloat, weight: NSFont.Weight, x: CGFloat, middle: CGFloat
    ) {
        let string = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1),
            ])
        let line = string.size()
        string.draw(at: CGPoint(x: x, y: height - middle - line.height / 2))
    }
}
