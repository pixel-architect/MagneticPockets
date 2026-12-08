import AppKit

/// Hand-drawn magnet mark: the classic horseshoe silhouette — a wide arch
/// with two legs and flat-cut pole ends — as a monochrome template image
/// so it adapts to light/dark menu bars.
///
/// SF Symbols has no "magnet" glyph on this OS (probed: nil), so the mark
/// is drawn in code. The drawing-handler NSImage is resolution-independent
/// (it re-renders at any backing scale).
enum MagnetMark {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let legX: CGFloat = 4.2          // left leg centerline
            let legGap: CGFloat = 9.6        // distance between leg centerlines
            let archY: CGFloat = 10.8        // arch centerline height
            let radius: CGFloat = legGap / 2 // arch radius
            let bottom: CGFloat = 3.2        // flat pole ends
            let strokeWidth: CGFloat = 3.6

            let glyph = NSBezierPath()
            glyph.lineWidth = strokeWidth
            glyph.lineCapStyle = .butt       // flat-cut pole ends
            glyph.lineJoinStyle = .round
            glyph.move(to: NSPoint(x: legX, y: bottom))
            glyph.line(to: NSPoint(x: legX, y: archY))
            glyph.appendArc(
                withCenter: NSPoint(x: legX + radius, y: archY),
                radius: radius,
                startAngle: 180, endAngle: 0, clockwise: true
            )
            glyph.line(to: NSPoint(x: legX + legGap, y: bottom))

            NSColor.black.setStroke()
            glyph.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
