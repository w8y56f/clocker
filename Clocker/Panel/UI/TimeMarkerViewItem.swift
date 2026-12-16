// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

class TimeMarkerViewItem: NSCollectionViewItem {
    static let topConstraintIdentifier = "constrainFromTop"
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("HourMarkerViewItem")
    @IBOutlet var verticalLineView: NSView!

    private var originMarker: NSView?

    func setup(with index: Int, isOrigin: Bool) {
        for constraint in view.constraints where constraint.identifier == Self.topConstraintIdentifier {
            constraint.constant = index.isMultiple(of: 4) ? 0 : 12
        }
        verticalLineView.wantsLayer = true
        verticalLineView.layer?.backgroundColor = NSColor.lightGray.cgColor
        verticalLineView.isHidden = isOrigin

        if isOrigin, originMarker == nil {
            let marker = TimeScrollerOriginMarker()
            marker.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(marker)
            NSLayoutConstraint.activate([
                marker.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                marker.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                marker.widthAnchor.constraint(equalToConstant: 10),
                marker.heightAnchor.constraint(equalToConstant: 20),
            ])
            originMarker = marker
        }
        originMarker?.isHidden = !isOrigin
    }

    override var acceptsFirstResponder: Bool {
        return false
    }
}

private final class TimeScrollerOriginMarker: NSView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius: CGFloat = 4
        let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                              width: radius * 2, height: radius * 2))
        path.move(to: NSPoint(x: center.x, y: bounds.minY + 1))
        path.line(to: NSPoint(x: center.x, y: center.y - radius))
        path.move(to: NSPoint(x: center.x, y: center.y + radius))
        path.line(to: NSPoint(x: center.x, y: bounds.maxY - 1))
        NSColor.systemBlue.setStroke()
        path.lineWidth = 2
        path.stroke()
    }
}
