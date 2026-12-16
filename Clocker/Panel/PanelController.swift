// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import CoreLoggerKit

class PanelController: ParentPanelController {
    @objc dynamic var hasActivePanel: Bool = false
    private(set) var isPinned = false
    private var unpinnedHidesOnDeactivate = true
    
    
    override func windowDidLoad() {
        super.windowDidLoad()
    }
    
    override func awakeFromNib() {
        super.awakeFromNib()
        
        enablePerformanceLoggingIfNeccessary()
        
        window?.title = "Clocker Panel"
        window?.setAccessibilityIdentifier("Clocker Panel")
        // Otherwise, the panel can be dragged around while we try to scroll through the modern slider
        window?.isMovableByWindowBackground = false
        window?.isMovable = false
        
        if let panel = window {
            unpinnedHidesOnDeactivate = panel.hidesOnDeactivate
            panel.acceptsMouseMovedEvents = true
            panel.level = .popUpMenu
            panel.isOpaque = false
            panel.backgroundColor = NSColor.clear
        }
        
        
        super.updatePanelColor()
        
        super.updateDefaultPreferences()
    }
    
    private func enablePerformanceLoggingIfNeccessary() {
        if !ProcessInfo.processInfo.environment.keys.contains("ENABLE_PERF_LOGGING") {
            PerfLogger.disable()
        }
    }
    
    private func positionPanel(below statusItemFrame: NSRect, on screenFrame: NSRect) {
        guard let window else { return }

        let screenInset: CGFloat = 10
        let centeredX = (statusItemFrame.midX - window.frame.width / 2).rounded()
        let minimumX = screenFrame.minX + screenInset
        let maximumX = max(minimumX, screenFrame.maxX - window.frame.width - screenInset)
        let x = min(max(centeredX, minimumX), maximumX)
        window.setFrameTopLeftPoint(NSPoint(x: x, y: statusItemFrame.minY - 2))

        let screenAnchor = NSPoint(x: statusItemFrame.midX, y: statusItemFrame.minY)
        let windowAnchor = window.convertPoint(fromScreen: screenAnchor)
        backgroundView.arrowX = backgroundView.convert(windowAnchor, from: nil).x
        window.invalidateShadow()
    }

    func open() {
        PerfLogger.startMarker("Open")
        
        guard isWindowLoaded == true else {
            return
        }
        
        super.dismissRowActions()
        
        updateDefaultPreferences()
        
        setupUpcomingEventViewCollectionViewIfNeccesary()
        
        centerTimeScroller()

        reviewView.isHidden = !ReviewController.canPrompt()
        
        reviewView.layer?.backgroundColor = NSColor.clear.cgColor
        
        setPanelFrame()
        
        startWindowTimer()
        
        if DataStore.shared().shouldDisplay(ViewType.upcomingEventView) {
            retrieveCalendarEvents()
        } else {
            removeUpcomingEventView()
            super.setScrollViewConstraint()
        }
        
        // This is done to make the UI look updated.
        mainTableView.reloadData()
        
        log()
        
        PerfLogger.endMarker("Open")
    }
    
    // New way to set the panel's frame.
    // This takes into account the screen's dimensions.
    private func setPanelFrame() {
        PerfLogger.startMarker("Set Panel Frame")
        
        guard let appDelegate = NSApplication.shared.delegate as? AppDelegate else {
            return
        }
        
        guard let statusButton = appDelegate.statusItemForPanel().statusItem.button,
              let statusWindow = statusButton.window,
              let screen = statusWindow.screen ?? NSScreen.main else { return }

        let buttonFrame = statusButton.convert(statusButton.bounds, to: nil)
        var statusItemFrame = statusWindow.convertToScreen(buttonFrame)
        statusItemFrame.origin.y = min(statusItemFrame.minY, screen.frame.maxY)
        positionPanel(below: statusItemFrame, on: screen.frame)
        PerfLogger.endMarker("Set Panel Frame")
    }
    
    private func log() {
        PerfLogger.startMarker("Logging")
        
        let preferences = DataStore.shared().timezones()
        
        guard let theme = DataStore.shared().retrieve(key: UserDefaultKeys.themeKey) as? NSNumber,
              let displayFutureSliderKey = DataStore.shared().retrieve(key: UserDefaultKeys.themeKey) as? NSNumber,
              let showAppInForeground = DataStore.shared().retrieve(key: UserDefaultKeys.showAppInForeground) as? NSNumber,
              let relativeDateKey = DataStore.shared().retrieve(key: UserDefaultKeys.relativeDateKey) as? NSNumber,
              let fontSize = DataStore.shared().retrieve(key: UserDefaultKeys.userFontSizePreference) as? NSNumber,
              let sunriseTime = DataStore.shared().retrieve(key: UserDefaultKeys.sunriseSunsetTime) as? NSNumber,
              let showDayInMenu = DataStore.shared().retrieve(key: UserDefaultKeys.showDayInMenu) as? NSNumber,
              let showDateInMenu = DataStore.shared().retrieve(key: UserDefaultKeys.showDateInMenu) as? NSNumber,
              let showPlaceInMenu = DataStore.shared().retrieve(key: UserDefaultKeys.showPlaceInMenu) as? NSNumber,
              let showUpcomingEventView = DataStore.shared().retrieve(key: UserDefaultKeys.showUpcomingEventView) as? String,
              let country = Locale.autoupdatingCurrent.region?.identifier
        else {
            return
        }
        
        var relativeDate = "Relative"
        
        if relativeDateKey.isEqual(to: NSNumber(value: 1)) {
            relativeDate = "Actual Day"
        } else if relativeDateKey.isEqual(to: NSNumber(value: 2)) {
            relativeDate = "Date"
        }
        
        let panelEvent: [String: Any] = [
            "Theme": theme.isEqual(to: NSNumber(value: 0)) ? "Default" : "Black",
            "Display Future Slider": displayFutureSliderKey.isEqual(to: NSNumber(value: 0)) ? "Yes" : "No",
            "Clocker mode": showAppInForeground.isEqual(to: NSNumber(value: 0)) ? "Menubar" : "Floating",
            "Relative Date": relativeDate,
            "Font Size": fontSize,
            "Sunrise Sunset": sunriseTime.isEqual(to: NSNumber(value: 0)) ? "Yes" : "No",
            "Show Day in Menu": showDayInMenu.isEqual(to: NSNumber(value: 0)) ? "Yes" : "No",
            "Show Date in Menu": showDateInMenu.isEqual(to: NSNumber(value: 0)) ? "Yes" : "No",
            "Show Place in Menu": showPlaceInMenu.isEqual(to: NSNumber(value: 0)) ? "Yes" : "No",
            "Show Upcoming Event View": showUpcomingEventView == "YES" ? "Yes" : "No",
            "Country": country,
            "Calendar Access Provided": EventCenter.sharedCenter().calendarAccessGranted() ? "Yes" : "No",
            "Number of Timezones": preferences.count,
        ]
        
        Logger.log(object: panelEvent, for: "openedPanel")
        
        PerfLogger.endMarker("Logging")
    }
    
    private func startWindowTimer() {
        PerfLogger.startMarker("Start Window Timer")
        
        stopMenubarTimerIfNeccesary()
        
        if let timer = parentTimer, timer.state == .paused {
            parentTimer?.start()
            
            PerfLogger.endMarker("Start Window Timer")
            
            return
        }
        
        startTimer()
        
        PerfLogger.endMarker("Start Window Timer")
    }
    
    private func startTimer() {
        Logger.info("Start timer called")
        
        parentTimer = Repeater(interval: .seconds(1), mode: .infinite) { _ in
            OperationQueue.main.addOperation {
                self.updateTime()
            }
        }
        parentTimer!.start()
    }
    
    private func stopMenubarTimerIfNeccesary() {
        let count = DataStore.shared().menubarTimezones()?.count ?? 0
        
        if count >= 1 || DataStore.shared().shouldDisplay(.showMeetingInMenubar) {
            if let delegate = NSApplication.shared.delegate as? AppDelegate {
                Logger.info("We will be invalidating the menubar timer as we want the parent timer to take care of both panel and menubar ")
                
                delegate.invalidateMenubarTimer(false)
            }
        }
    }
    
    func cancelOperation() {
        setActivePanel(newValue: false)
    }
    
    func hasActivePanelGetter() -> Bool {
        return hasActivePanel
    }
    
    func minimize() {
        let delegate = NSApplication.shared.delegate as? AppDelegate
        let count = DataStore.shared().menubarTimezones()?.count ?? 0
        if count >= 1 || DataStore.shared().shouldDisplay(.showMeetingInMenubar) == true {
            if let handler = delegate?.statusItemForPanel(), let timer = handler.menubarTimer, !timer.isValid {
                delegate?.setupMenubarTimer()
            }
        }
        
        parentTimer?.pause()
        
        updatePopoverDisplayState()
        
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0.1
        window?.animator().alphaValue = 0
        additionalOptionsPopover?.close()
        NSAnimationContext.endGrouping()
        
        window?.orderOut(nil)
        
        datasource = nil
        parentTimer?.pause()
        parentTimer = nil
    }
    
    func setPinned(_ pinned: Bool) {
        let shouldPin = pinned && hasActivePanel && window?.isVisible == true
        guard isPinned != shouldPin || keepOnTopButton?.state != (shouldPin ? .on : .off) else { return }

        isPinned = shouldPin
        window?.hidesOnDeactivate = shouldPin ? false : unpinnedHidesOnDeactivate
        window?.level = shouldPin ? .floating : .popUpMenu
        keepOnTopButton?.state = shouldPin ? .on : .off
        refreshKeepOnTopButton()
    }

    func setActivePanel(newValue: Bool) {
        hasActivePanel = newValue
        if newValue {
            open()
        } else {
            setPinned(false)
            let appDelegate = NSApplication.shared.delegate as? AppDelegate
            appDelegate?.statusItemForPanel().statusItem.button?.state = .off
            minimize()
        }
    }
    
    class func panel() -> PanelController? {
        let panel = NSApplication.shared.windows.compactMap { window -> PanelController? in
            
            guard let parent = window.windowController as? PanelController else {
                return nil
            }
            
            return parent
        }
        
        return panel.first
    }
    
    override func showNotesPopover(forRow row: Int, relativeTo positioningRect: NSRect, andButton target: NSButton!) -> Bool {
        if additionalOptionsPopover == nil {
            additionalOptionsPopover = NSPopover()
        }
        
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
        
        popover.show(relativeTo: positioningRect,
                     of: target,
                     preferredEdge: .minX)
        
        if let timer = parentTimer, timer.state == .paused {
            timer.start()
        }
        
        return true
    }
    
    func setupMenubarTimer() {
        if let appDelegate = NSApplication.shared.delegate as? AppDelegate {
            appDelegate.setupMenubarTimer()
        }
    }
    
    func pauseTimer() {
        if let timer = parentTimer {
            timer.pause()
        }
    }
    
    func refreshBackgroundView() {
        backgroundView.setNeedsDisplay(backgroundView.bounds)
    }
    
    override func scrollWheel(with event: NSEvent) {
        if event.phase == NSEvent.Phase.ended {
            Logger.log(object: nil, for: "Scroll Event Ended")
        }
        
        // We only want to move the slider if the slider is visible.
        // If the parent view is hidden, then that doesn't automatically mean that all the childViews are also hidden
        // Hence, check if the parent view is totally hidden or not..
        if modernSlider.isHidden {
            // TODO: Move modern slider
        }
    }
}

extension PanelController: NSWindowDelegate {
    func windowWillClose(_: Notification) {
        parentTimer = nil
        setActivePanel(newValue: false)
    }
    
    func windowDidResignKey(_: Notification) {
        guard !isPinned else { return }

        parentTimer = nil
        
        if let isVisible = window?.isVisible, isVisible == true {
            setActivePanel(newValue: false)
        }
        if let appDelegate = NSApplication.shared.delegate as? AppDelegate {
            appDelegate.statusItemForPanel().statusItem.button?.state = .off
        }
    }
}
