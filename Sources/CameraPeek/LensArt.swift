import AppKit

/// The camera lens of both the app icon and the menu-bar icon: metal barrel with a red ring, dark coated glass with
/// reflections. Drawn in a 1024-unit space centered at `center`.
enum LensArt {
    static let center = NSPoint(x: 512, y: 512)
    /// Radius of the barrel.
    static let radius: CGFloat = 330

    static func draw(shadow: Bool) {
        if shadow {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(white: 0, alpha: 0.45)
            shadow.shadowBlurRadius = 40
            shadow.shadowOffset = NSSize(width: 0, height: -18)
            NSGraphicsContext.saveGraphicsState()
            shadow.set()
            rgb(0.10, 0.10, 0.12).setFill()
            circle(radius).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGradient(starting: rgb(0.34, 0.35, 0.38), ending: rgb(0.08, 0.08, 0.10))?.draw(in: circle(radius), angle: 90)
        let edge = circle(radius - 4)
        edge.lineWidth = 8
        NSColor(white: 1, alpha: 0.25).setStroke()
        edge.stroke()
        let redRing = circle(292)
        redRing.lineWidth = 14
        rgb(0.86, 0.12, 0.14).setStroke()
        redRing.stroke()
        rgb(0.04, 0.04, 0.05).setFill()
        circle(272).fill()

        // Glass: deep blue at the center, black at the edge.
        NSGradient(starting: rgb(0.20, 0.24, 0.50), ending: rgb(0.02, 0.02, 0.06))?
            .draw(in: circle(224), relativeCenterPosition: NSPoint(x: -0.15, y: 0.15))
        let innerElement = circle(132)
        innerElement.lineWidth = 6
        NSColor(white: 1, alpha: 0.12).setStroke()
        innerElement.stroke()
        let glassEdge = circle(224)
        glassEdge.lineWidth = 6
        NSColor(white: 1, alpha: 0.18).setStroke()
        glassEdge.stroke()

        // Reflections of the coatings: white at the upper left, green and purple at the lower right.
        arc(radius: 168, from: 112, to: 158, width: 30, color: NSColor(white: 1, alpha: 0.75))
        arc(radius: 120, from: 120, to: 140, width: 18, color: NSColor(white: 1, alpha: 0.45))
        arc(radius: 160, from: 292, to: 322, width: 20, color: rgb(0.45, 0.95, 0.70, 0.6))
        arc(radius: 186, from: 300, to: 318, width: 12, color: rgb(0.75, 0.45, 1.0, 0.55))
        NSColor(white: 1, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 92, y: center.y + 60, width: 26, height: 26)).fill()
    }

    /// The lens as a template image draws it: shades of one color through opacity, light like a menu-bar symbol.
    /// Barrel edge, ring, and glass edge as lines; faint barrel face and glass; solid reflections.
    static func drawTemplate() {
        func shade(_ alpha: CGFloat) -> NSColor { NSColor(white: 0, alpha: alpha) }
        func ring(radius: CGFloat, width: CGFloat, alpha: CGFloat) {
            let path = circle(radius)
            path.lineWidth = width
            shade(alpha).setStroke()
            path.stroke()
        }
        shade(0.18).setFill()
        circle(300).fill()
        ring(radius: 312, width: 55, alpha: 1)
        ring(radius: 262, width: 25, alpha: 0.75)
        NSGradient(starting: shade(0.3), ending: shade(0.12))?
            .draw(in: circle(224), relativeCenterPosition: NSPoint(x: -0.15, y: 0.15))
        ring(radius: 224, width: 25, alpha: 0.9)
        // Reflections replace what is under them, so they are solid over the glass.
        NSGraphicsContext.current?.compositingOperation = .copy
        arc(radius: 160, from: 108, to: 160, width: 53, color: shade(1))
        arc(radius: 158, from: 292, to: 320, width: 35, color: shade(0.85))
        shade(1).setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 26, y: center.y + 50, width: 44, height: 44)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    private static func circle(_ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func arc(radius: CGFloat, from start: CGFloat, to end: CGFloat, width: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.appendArc(withCenter: center, radius: radius, startAngle: start, endAngle: end)
        path.lineWidth = width
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }
}
