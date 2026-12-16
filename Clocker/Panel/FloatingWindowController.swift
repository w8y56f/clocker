// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa

class FloatingWindowController: ParentPanelController {
    private var repeater: Repeater?
    private var isShakingForAttention = false

    static var sharedWindow = FloatingWindowController(windowNibName: .panel)

    override func windowDidLoad() {
        super.windowDidLoad()
        window?.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window?.standardWindowButton(.zoomButton)?.isHidden = true
    }

    class func shared() -> FloatingWindowController {
        return sharedWindow
    }

    override func awakeFromNib() {
        super.awakeFromNib()
        setup()
        windowFrameAutosaveName = NSWindow.FrameAutosaveName("FloatingWindowAutoSave")
        if let window, window.frame.width != 300 {
            var frame = window.frame
            frame.size.width = 300
            window.setFrame(frame, display: false)
        }
        dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US")

        NotificationCenter.default.addObserver(self,
                                               selector: #selector(themeChanges),
                                               name: Notification.Name.themeDidChange,
                                               object: nil)

        updateTheme()

        updateDefaultPreferences()


        reviewView.isHidden = !showReviewCell


        mainTableView.setAccessibility("FloatingTableView")
    }

    override func setScrollViewConstraint() {
        super.setScrollViewConstraint()

        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        var maximumFrame = window.frame
        maximumFrame.size.height = min(window.maxSize.height, screen.visibleFrame.height)
        let contentHeight = window.contentRect(forFrameRect: maximumFrame).height
        let controlsHeight = max(0, stackView.fittingSize.height - scrollViewHeight.constant)
        let availableListHeight = max(1, contentHeight - controlsHeight - panelContentTopInset.constant)
        scrollViewHeight.constant = min(scrollViewHeight.constant, availableListHeight)
    }

    override func updatePanelColor() {
        super.updatePanelColor()
        updateTheme()
    }

    override func showNotesPopover(forRow row: Int, relativeTo positioningRect: NSRect, andButton target: NSButton!) -> Bool {
        guard let popover = additionalOptionsPopover else {
            return false
        }

        target.image = Themer.shared().extraOptionsHighlightedImage()

        if popover.isShown, row == previousPopoverRow {
            popover.close()
            target.image = Themer.shared().extraOptionsImage()
            previousPopoverRow = -1
            return false
        }

        previousPopoverRow = row

        super.showNotesPopover(forRow: row, relativeTo: positioningRect, andButton: target)

        guard let contentView = window?.contentView else {
            assertionFailure("Window was unexpectedly nil")
            return false
        }

        popover.show(relativeTo: positioningRect,
                     of: contentView,
                     preferredEdge: .minX)
        return true
    }

    private func updateTheme() {
        let shared = Themer.shared()

        if let panel = window {
            panel.acceptsMouseMovedEvents = true
            panel.level = .popUpMenu
            panel.isOpaque = false
        }

        shutdownButton.image = shared.shutdownImage()
        preferencesButton.image = shared.preferenceImage()
        pinButton.image = shared.pinImage()
        sharingButton.image = shared.sharingImage()
        sharingButton.alternateImage = shared.sharingImageAlternate()
        mainTableView.backgroundColor = shared.mainBackgroundColor()
        window?.backgroundColor = shared.mainBackgroundColor()
    }

    @objc override func updateDefaultPreferences() {
        super.updateDefaultPreferences()

        updateTime()

        mainTableView.backgroundColor = Themer.shared().mainBackgroundColor()
    }

    @objc override func updateTime() {
        retrieveCalendarEvents()
        super.updateTime()
    }

    @objc func themeChanges() {
        updateTheme()
        super.updatePanelColor()
        mainTableView.reloadData()
    }

    private func setup() {
        guard let window else { return }

        window.styleMask.formUnion([.titled, .closable, .resizable])
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        backgroundView.drawsMenuBarOutline = false
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 300, height: 50)
        window.maxSize = NSSize(width: 300, height: 800)
        window.collectionBehavior = .canJoinAllSpaces
        panelContentTopInset.constant = 8
    }

    func startWindowTimer() {
        repeater = Repeater(interval: .seconds(1), mode: .infinite) { _ in
            OperationQueue.main.addOperation {
                self.updateTime()
            }
        }
        repeater!.start()

        super.dismissRowActions()
    }

    func shakeForAttention() {
        guard !isShakingForAttention,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let window, window.isVisible else { return }

        isShakingForAttention = true
        let origin = window.frame.origin
        Task { @MainActor in
            var lastOrigin = origin
            defer {
                if window.frame.origin == lastOrigin {
                    window.setFrameOrigin(origin)
                }
                isShakingForAttention = false
            }

            let steps = 14
            for step in 1..<steps {
                try? await Task.sleep(for: .milliseconds(16))
                guard window.isVisible, window.frame.origin == lastOrigin else { return }
                let progress = Double(step) / Double(steps)
                let offset = 6 * sin(progress * 4 * .pi) * (1 - progress)
                window.setFrameOrigin(NSPoint(x: origin.x + offset, y: origin.y))
                lastOrigin = window.frame.origin
            }
        }
    }

    override func showWindow(_: Any?) {
        super.showWindow(nil)
        updateDefaultPreferences()
        updateTimeScrollerVisibility()
        centerTimeScroller()
        determineUpcomingViewVisibility()
        setScrollViewConstraint()
    }
}

extension NSView {
    func setAccessibility(_ identifier: String) {
        setAccessibilityEnabled(true)
        setAccessibilityIdentifier(identifier)
    }
}

extension FloatingWindowController: NSWindowDelegate {
    func windowWillClose(_: Notification) {
        setTimezoneDatasourceSlider(sliderValue: 0)

        if let timer = repeater {
            timer.pause()
            repeater = nil
        }
    }
}
