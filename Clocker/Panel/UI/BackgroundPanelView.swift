// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

class BackgroundPanelView: NSView {
    private static let arrowHeight: CGFloat = 7
    private static let arrowHalfWidth: CGFloat = 7
    private static let cornerRadius: CGFloat = 8
    private static let borderWidth: CGFloat = 1

    var drawsMenuBarOutline = true {
        didSet { needsDisplay = true }
    }

    var arrowX: CGFloat? {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let themer = Themer.shared()
        guard drawsMenuBarOutline else {
            themer.mainBackgroundColor().setFill()
            dirtyRect.fill()
            return
        }

        NSColor.clear.set()
        bounds.fill(using: .copy)

        let rect = bounds.insetBy(dx: Self.borderWidth, dy: Self.borderWidth)
        let top = rect.maxY - (arrowX == nil ? 0 : Self.arrowHeight)
        let cornerRadius = Self.cornerRadius
        let outline = NSBezierPath()
        outline.move(to: NSPoint(x: rect.minX + cornerRadius, y: top))
        if let arrowX {
            let arrowInset = cornerRadius + Self.arrowHalfWidth
            let center = min(max(arrowX, rect.minX + arrowInset), rect.maxX - arrowInset)
            outline.line(to: NSPoint(x: center - Self.arrowHalfWidth, y: top))
            outline.line(to: NSPoint(x: center, y: rect.maxY))
            outline.line(to: NSPoint(x: center + Self.arrowHalfWidth, y: top))
        }
        outline.appendArc(from: NSPoint(x: rect.maxX, y: top),
                          to: NSPoint(x: rect.maxX, y: rect.minY), radius: cornerRadius)
        outline.appendArc(from: NSPoint(x: rect.maxX, y: rect.minY),
                          to: NSPoint(x: rect.minX, y: rect.minY), radius: cornerRadius)
        outline.appendArc(from: NSPoint(x: rect.minX, y: rect.minY),
                          to: NSPoint(x: rect.minX, y: top), radius: cornerRadius)
        outline.appendArc(from: NSPoint(x: rect.minX, y: top),
                          to: NSPoint(x: rect.maxX, y: top), radius: cornerRadius)
        outline.close()

        themer.mainBackgroundColor().setFill()
        outline.fill()
        themer.panelCardBorderColor().setStroke()
        outline.lineWidth = Self.borderWidth
        outline.stroke()
    }

    override var allowsVibrancy: Bool {
        return true
    }
}
