// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

class ParentViewController: NSViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        if let view = view as? ParentView {
            view.wantsLayer = true
        }

        localizeControls(in: view)

        NotificationCenter.default.addObserver(self, selector: #selector(refreshInterfaceLanguage),
                                               name: .interfaceLanguageDidChange, object: nil)
    }
    @objc func refreshInterfaceLanguage() {
        localizeControls(in: view)
    }

    func localizeControls(in root: NSView) {
        if let tabs = root as? NSTabView {
            for item in tabs.tabViewItems {
                if let content = item.view, !tabs.subviews.contains(content) {
                    localizeControls(in: content)
                }
            }
        }
        for control in root.subviews {
            if let segments = control as? NSSegmentedControl {
                for index in 0..<segments.segmentCount {
                    let text = segments.label(forSegment: index) ?? ""
                    let key = ["是": "Yes", "否": "No", "显示": "Show", "隐藏": "Hide"][text] ?? text
                    segments.setLabel(key.localized(), forSegment: index)
                }
            }
            localizeControls(in: control)
        }
    }
}

class ParentView: NSView {
    override func updateLayer() {
        super.updateLayer()
        layer?.backgroundColor = Themer.shared().mainBackgroundColor().cgColor

        if let controller = window?.windowController?.contentViewController as? PermissionsViewController {
            [controller.calendarContainerView, controller.remindersContainerView].forEach { $0?.applyShadow() }
        }
    }
}
