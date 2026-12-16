// Copyright © 2015–2026 Adrak Studio LLC

import AppKit
import Cocoa

class TextViewWithPlaceholder: NSTextView {
    private var placeholder: NSAttributedString { Self.makePlaceHolder() }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    class func makePlaceHolder() -> NSAttributedString {
        if let placeHolderFont = NSFont(name: "Avenir", size: 14) {
            let textDict = [
                NSAttributedString.Key.foregroundColor: NSColor.gray,
                NSAttributedString.Key.font: placeHolderFont,
            ]
            return NSAttributedString(string: " " + "Add your notes here.".localized(), attributes: textDict)
        }
        return NSAttributedString(string: " " + "Add your notes here.".localized())
    }

    override func becomeFirstResponder() -> Bool {
        setNeedsDisplay(frame)
        return super.becomeFirstResponder()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string == UserDefaultKeys.emptyString, self != window?.firstResponder {
            placeholder.draw(at: NSPoint(x: 0, y: 0))
        }
    }

    override func resignFirstResponder() -> Bool {
        setNeedsDisplay(frame)
        return super.resignFirstResponder()
    }
}
