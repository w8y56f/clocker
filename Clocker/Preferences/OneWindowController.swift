// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

class CenteredTabViewController: NSTabViewController {
    static let settingsContentSize = NSSize(width: 635, height: 556)

    override func viewDidLoad() {
        super.viewDidLoad()

        // AppKit otherwise sizes a toolbar tab window to the selected page's fitting size.
        let size = Self.settingsContentSize
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: size.width),
            view.heightAnchor.constraint(equalToConstant: size.height),
        ])
        refreshTabLabels()
    }

    func refreshTabLabels() {
        let toolbarItems = view.window?.toolbar?.items ?? []
        for item in tabViewItems {
            guard let identifier = item.identifier as? String else { continue }
            let title = identifier.localized()
            if let toolbarItem = toolbarItems.first(where: {
                $0.itemIdentifier.rawValue == identifier || $0.label == item.label
            }) {
                toolbarItem.label = title
                toolbarItem.paletteLabel = title
            }
            item.label = title
        }
    }
}

class OneWindowController: NSWindowController {
    private var themeDidChangeNotification: NSObjectProtocol?

    override func windowDidLoad() {
        super.windowDidLoad()
        setup()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshInterfaceLanguage),
                                               name: .interfaceLanguageDidChange, object: nil)

        themeDidChangeNotification = NotificationCenter.default.addObserver(forName: .themeDidChangeNotification, object: nil, queue: OperationQueue.main) { _ in

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 1
                context.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeOut)
                self.window?.animator().backgroundColor = Themer.shared().mainBackgroundColor()
            }

            self.setupToolbarImages()
        }
    }

    deinit {
        if let themeDidChangeNotif = themeDidChangeNotification {
            NotificationCenter.default.removeObserver(themeDidChangeNotif)
        }
    }

    private func setup() {
        setupWindow()
        setupToolbarImages()
    }

    private func setupWindow() {
        window?.title = "Settings".localized()
        window?.titlebarAppearsTransparent = true
        window?.backgroundColor = Themer.shared().mainBackgroundColor()
        window?.identifier = NSUserInterfaceItemIdentifier("Preferences")
        window?.setContentSize(CenteredTabViewController.settingsContentSize)
    }

    @objc private func refreshInterfaceLanguage() {
        window?.title = "Settings".localized()
        (contentViewController as? CenteredTabViewController)?.refreshTabLabels()
    }

    private func setupToolbarImages() {
        guard let tabViewController = contentViewController as? CenteredTabViewController else {
            return
        }

        let themer = Themer.shared()
        var identifierTOImageMapping: [String: NSImage] = ["Appearance Tab": themer.appearanceTabImage(),
                                                           "Calendar Tab": themer.calendarTabImage(),
                                                           "Permissions Tab": themer.privacyTabImage()]

        if let prefsTabImage = themer.generalTabImage() {
            identifierTOImageMapping["Preferences Tab"] = prefsTabImage
        }

        if let aboutTabImage = themer.aboutTabImage() {
            identifierTOImageMapping["About Tab"] = aboutTabImage
        }

        tabViewController.tabViewItems.forEach { tabViewItem in
            let identity = (tabViewItem.identifier as? String) ?? ""
            if identifierTOImageMapping[identity] != nil {
                tabViewItem.image = identifierTOImageMapping[identity]
            }
        }
    }

    override func showWindow(_ sender: Any?) {
        guard let window else { return }

        NSApp.setActivationPolicy(.regular)
        super.showWindow(sender)
        if window.isMiniaturized {
            window.deminiaturize(sender)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(sender)
    }

    func openPermissionsPane() {
        openPreferenceTab(at: 3)
    }

    func openGeneralPane() {
        openPreferenceTab(at: 0)
    }

    private func openPreferenceTab(at index: Int) {
        guard let tabViewController = window?.contentViewController as? CenteredTabViewController else { return }
        tabViewController.selectedTabViewItemIndex = index
        showWindow(nil)
    }
}

extension OneWindowController: NSWindowDelegate {
    func windowWillClose(_: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
