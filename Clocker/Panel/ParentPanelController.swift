// Copyright © 2015–2026 Adrak Studio LLC

import Cocoa
import CoreLoggerKit
import CoreModelKit
import EventKit

struct PanelConstants {
    static let notReallyButtonTitle = "Not Really"
    static let feedbackString = "Mind giving feedback?"
    static let noThanksTitle = "No, thanks"
    static let yesWithQuestionMark = "Yes?"
    static let yesWithExclamation = "Yes!"
    static let modernSliderPointsInADay = 96
}

class ParentPanelController: NSWindowController {
    private var futureSliderObserver: NSKeyValueObservation?
    private var userFontSizeSelectionObserver: NSKeyValueObservation?
    private var futureSliderRangeObserver: NSKeyValueObservation?
    
    private var eventStoreChangedNotification: NSObjectProtocol?
    
    var dateFormatter = DateFormatter()
    
    var futureSliderValue: Int = 0
    
    var parentTimer: Repeater?
    
    var showReviewCell: Bool = false
    
    var previousPopoverRow: Int = -1
    
    var additionalOptionsPopover: NSPopover?
    
    var datasource: TimezoneDataSource?
    
    private var feedbackWindow: AppFeedbackWindowController?
    
    private var notePopover: NotesPopover?
    
    @IBOutlet var backgroundView: BackgroundPanelView!
    @IBOutlet var panelContentTopInset: NSLayoutConstraint!
    @IBOutlet var mainTableView: PanelTableView!
    
    @IBOutlet var stackView: NSStackView!
    
    @IBOutlet var scrollViewHeight: NSLayoutConstraint!
    
    @IBOutlet var reviewView: NSView!
    
    @IBOutlet var leftField: NSTextField!
    
    @IBOutlet var sharingButton: NSButton!
    
    @IBOutlet var leftButton: NSButton!
    
    @IBOutlet var rightButton: NSButton!
    
    @IBOutlet var shutdownButton: NSButton!
    
    @IBOutlet var preferencesButton: NSButton!
    
    @IBOutlet var pinButton: NSButton!
    @IBOutlet var keepOnTopButton: NSButton!
    
    @IBOutlet var roundedDateView: NSView!
    
    // Modern Slider
    public var currentCenterIndexPath: Int = -1
    public var closestQuarterTimeRepresentation: Date?
    @IBOutlet var modernSlider: NSCollectionView!
    @IBOutlet var modernSliderLabel: NSTextField!
    @IBOutlet var scrollerPastLabel: NSTextField!
    @IBOutlet var scrollerFutureLabel: NSTextField!
    @IBOutlet var modernContainerView: ModernSliderContainerView!
    @IBOutlet var goBackwardsButton: NSButton!
    @IBOutlet var goForwardButton: NSButton!
    @IBOutlet var resetModernSliderButton: NSButton!
    
    // Upcoming Events
    @IBOutlet var upcomingEventCollectionView: NSCollectionView!
    @IBOutlet var upcomingEventContainerView: NSView!
    public var upcomingEventsDataSource: UpcomingEventsDataSource?
    
    var defaultPreferences: [Data] {
        return DataStore.shared().timezones()
    }
    
    deinit {
        datasource = nil
        
        if let eventStoreNotif = eventStoreChangedNotification {
            NotificationCenter.default.removeObserver(eventStoreNotif)
        }
        
        [futureSliderObserver, userFontSizeSelectionObserver, futureSliderRangeObserver].forEach {
            $0?.invalidate()
        }
    }
    
    private func setupObservers() {
        futureSliderObserver = UserDefaults.standard.observe(\.displayFutureSlider, options: [.new]) { _, _ in
            self.updateTimeScrollerVisibility()
            self.centerTimeScroller()
            self.updateTableContent()
            self.setScrollViewConstraint()
        }

        userFontSizeSelectionObserver = UserDefaults.standard.observe(\.userFontSize, options: [.new]) { _, change in
            if let newFontSize = change.newValue {
                Logger.log(object: ["FontSize": newFontSize], for: "User Font Size Preference")
                self.mainTableView.reloadData()
                self.setScrollViewConstraint()
            }
        }
        
        futureSliderRangeObserver = UserDefaults.standard.observe(\.sliderDayRange, options: [.new]) { _, change in
            if change.newValue != nil {
                self.adjustFutureSliderBasedOnPreferences()
                if self.modernSlider != nil {
                    self.modernSlider.reloadData()
                    self.centerTimeScroller()
                }
            }
        }
    }
    
    override func awakeFromNib() {
        super.awakeFromNib()
        
        // Setup table
        mainTableView.backgroundColor = NSColor.clear
        mainTableView.selectionHighlightStyle = .none
        mainTableView.enclosingScrollView?.hasVerticalScroller = false
        if #available(OSX 11.0, *) {
            mainTableView.style = .plain
        }
        
        // Setup images
        let sharedThemer = Themer.shared()
        shutdownButton.image = sharedThemer.shutdownImage()
        preferencesButton.image = sharedThemer.preferenceImage()
        pinButton.image = sharedThemer.pinImage()
        sharingButton.image = sharedThemer.sharingImage()
        sharingButton.alternateImage = sharedThemer.sharingImageAlternate()
        
        keepOnTopButton.setButtonType(.pushOnPushOff)
        keepOnTopButton.isEnabled = self is PanelController
        keepOnTopButton.wantsLayer = true
        keepOnTopButton.layer?.cornerRadius = 6

        // Setup KVO observers for user default changes
        setupObservers()
        
        updateReviewViewFontColor()
        
#if DEBUG
        stackView.arrangedSubviews.last?.toolTip = "Debug Mode"
#endif
        
        // Setup layers
        reviewView.wantsLayer = true
        
        // Setup notifications
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(themeChanged),
                                               name: Notification.Name.themeDidChange,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(systemTimezoneDidChange),
                                               name: NSNotification.Name.NSSystemTimeZoneDidChange,
                                               object: nil)
        
        NotificationCenter.default.addObserver(forName: DataStore.didSyncFromExternalSourceNotification,
                                               object: self,
                                               queue: OperationQueue.main)
        { [weak self] _ in
            if let sSelf = self {
                sSelf.mainTableView.reloadData()
                sSelf.setScrollViewConstraint()
            }
        }
        
        // Setup upcoming events view
        upcomingEventContainerView.setAccessibility("UpcomingEventView")
        determineUpcomingViewVisibility()
        setupUpcomingEventViewCollectionViewIfNeccesary()
        
        // Setup colors based on the curren theme
        themeChanged()
        
        updateTimeScrollerVisibility()

        // More UI adjustments
        sharingButton.sendAction(on: .leftMouseDown)
        adjustFutureSliderBasedOnPreferences()
        setupModernSliderIfNeccessary()
        refreshInterfaceLanguage()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshInterfaceLanguage),
                                               name: .interfaceLanguageDidChange, object: nil)
        if roundedDateView != nil {
            setupRoundedDateView()
        }
    }
    
    private func setupRoundedDateView() {
        roundedDateView.wantsLayer = true
        roundedDateView.layer?.cornerRadius = 12.0
        roundedDateView.layer?.masksToBounds = false
        roundedDateView.layer?.backgroundColor = Themer.shared().textBackgroundColor().cgColor
    }
    
    @objc func systemTimezoneDidChange() {
        OperationQueue.main.addOperation {
            let items = DataStore.shared().updateSystemTimezone(to: TimeZone.autoupdatingCurrent.identifier)
            self.updateDatasource(with: items)
            (NSApp.delegate as? AppDelegate)?.setupMenubarTimer()
        }
    }
    
    func determineUpcomingViewVisibility() {
        let showUpcomingEventView = DataStore.shared().shouldDisplay(ViewType.upcomingEventView)
        
        if showUpcomingEventView == false {
            upcomingEventContainerView?.isHidden = true
        } else {
            upcomingEventContainerView?.isHidden = false
            setupUpcomingEventView()
            eventStoreChangedNotification = NotificationCenter.default.addObserver(forName: NSNotification.Name.EKEventStoreChanged, object: self, queue: OperationQueue.main) { _ in
                self.fetchCalendarEvents()
            }
        }
    }
    
    private func adjustFutureSliderBasedOnPreferences() {
        setTimezoneDatasourceSlider(sliderValue: 0)
        updateTableContent()
    }
    
    private func setupUpcomingEventView() {
        let eventCenter = EventCenter.sharedCenter()
        
        if eventCenter.calendarAccessGranted() {
            // Nice. Events will be retrieved when we open the panel
        } else if eventCenter.calendarAccessNotDetermined() {
            upcomingEventCollectionView.reloadData()
        } else {
            removeUpcomingEventView()
        }
        
        themeChanged()
    }
    
    private func updateReviewViewFontColor() {
        let textColor = Themer.shared().mainTextColor()
        
        leftField.textColor = textColor
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        
        let styleAttributes = [
            NSAttributedString.Key.paragraphStyle: paragraphStyle,
            NSAttributedString.Key.font: NSFont(name: "Avenir-Light", size: 13) ?? NSFont.systemFont(ofSize: 13),
        ]
        
        let leftButtonAttributedTitle = NSAttributedString(string: leftButton.title, attributes: styleAttributes)
        leftButton.attributedTitle = leftButtonAttributedTitle
        
        let rightButtonAttributedTitle = NSAttributedString(string: rightButton.title, attributes: styleAttributes)
        rightButton.attributedTitle = rightButtonAttributedTitle
    }
    
    @objc private func refreshInterfaceLanguage() {
        preferencesButton.toolTip = "Add Location".localized()
        sharingButton.toolTip = "Copy All Times".localized()
        pinButton.toolTip = "Switch between Menubar/Floating mode.".localized()
        shutdownButton.toolTip = "More Options".localized()
        refreshKeepOnTopButton()
        refreshTimeScrollerLanguage()
        mainTableView.reloadData()
        upcomingEventCollectionView?.reloadData()
    }

    @objc func themeChanged() {
        let sharedThemer = Themer.shared()
        
        if upcomingEventContainerView?.isHidden == false {
            upcomingEventContainerView?.layer?.backgroundColor = NSColor.clear.cgColor
        }
        
        shutdownButton.image = sharedThemer.shutdownImage()
        preferencesButton.image = sharedThemer.preferenceImage()
        pinButton.image = sharedThemer.pinImage()
        sharingButton.image = sharedThemer.sharingImage()
        sharingButton.alternateImage = sharedThemer.sharingImageAlternate()
        
        if roundedDateView != nil {
            roundedDateView.layer?.backgroundColor = Themer.shared().textBackgroundColor().cgColor
        }
        
        refreshKeepOnTopButton()
        backgroundView?.needsDisplay = true
        modernContainerView?.needsDisplay = true
        modernSliderLabel?.textColor = sharedThemer.mainTextColor()
        let directionLabelColor = sharedThemer.mainTextColor().withAlphaComponent(0.65)
        scrollerPastLabel?.textColor = directionLabelColor
        scrollerFutureLabel?.textColor = directionLabelColor

        mainTableView.enumerateAvailableRowViews { _, row in
            let cell = self.mainTableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? TimezoneCellView
            cell?.updateCardAppearance()
        }

        updateReviewViewFontColor()
    }
    
    override func windowDidLoad() {
        super.windowDidLoad()
        additionalOptionsPopover = NSPopover()
    }
    
    func screenHeight() -> CGFloat {
        guard let main = NSScreen.main else { return 100 }
        
        let mouseLocation = NSEvent.mouseLocation
        
        var current = main.frame.height
        
        let activeScreens = NSScreen.screens.filter { current -> Bool in
            NSMouseInRect(mouseLocation, current.frame, false)
        }
        
        if let main = activeScreens.first {
            current = main.frame.height
        }
        
        return current
    }
    
    func invalidateMenubarTimer() {
        parentTimer = nil
    }
    
    
    func setScrollViewConstraint() {
        let preferences = defaultPreferences
        
        // This is for the Add Cell View case
        if preferences.isEmpty {
            scrollViewHeight.constant = 100.0
            return
        }

        mainTableView.layoutSubtreeIfNeeded()
        guard mainTableView.numberOfRows > 0 else { return }
        // The document view can fill its viewport even when the last card ends much higher.
        scrollViewHeight.constant = ceil(mainTableView.rect(ofRow: mainTableView.numberOfRows - 1).maxY)
        
        
        if DataStore.shared().shouldDisplay(ViewType.upcomingEventView) {
            if scrollViewHeight.constant > (screenHeight() - 160) {
                scrollViewHeight.constant = (screenHeight() - 160)
            }
        } else {
            if scrollViewHeight.constant > (screenHeight() - 100) {
                scrollViewHeight.constant = (screenHeight() - 100)
            }
        }

        if DataStore.shared().shouldDisplay(.futureSlider) {
            let isModernSliderDisplayed = DataStore.shared().retrieve(key: UserDefaultKeys.displayFutureSliderKey) as? NSNumber ?? 0
            if isModernSliderDisplayed == 0 {
                if scrollViewHeight.constant >= (screenHeight() - 200) {
                    scrollViewHeight.constant = (screenHeight() - 300)
                }
            } else {
                if scrollViewHeight.constant >= (screenHeight() - 200) {
                    scrollViewHeight.constant = (screenHeight() - 200)
                }
            }
        }
    }
    
    func updateDefaultPreferences() {
        PerfLogger.startMarker("Update Default Preferences")
        
        updatePanelColor()
        
        let store = DataStore.shared()
        let defaults = store.timezones()
        let convertedTimezones = defaults.map { data -> TimezoneData in
            TimezoneData.customObject(from: data)!
        }
        
        datasource = TimezoneDataSource(items: convertedTimezones, store: store)
        mainTableView.dataSource = datasource
        mainTableView.delegate = datasource
        mainTableView.panelDelegate = datasource
        
        updateDatasource(with: convertedTimezones)
        
        PerfLogger.endMarker("Update Default Preferences")
    }
    
    func updateDatasource(with timezones: [TimezoneData]) {
        updateTimeScrollerVisibility()
        datasource?.setItems(items: timezones)
        datasource?.setSlider(value: futureSliderValue)

        mainTableView.reloadData()
        setScrollViewConstraint()
    }
    
    func updatePanelColor() {
        window?.alphaValue = 1.0
    }
    
    func setTimezoneDatasourceSlider(sliderValue: Int) {
        futureSliderValue = sliderValue
        datasource?.setSlider(value: sliderValue)
    }
    
    @IBAction func openPreferences(_: NSButton) {
        updatePopoverDisplayState() // Popover's class has access to all timezones. Need to close the popover, so that we don't have two copies of selections
        openPreferencesWindow()
    }
    
    func deleteTimezone(at row: Int) {
        var defaults = defaultPreferences
        
        // Remove from panel
        defaults.remove(at: row)
        DataStore.shared().setTimezones(defaults)
        updateDefaultPreferences()
        
        NotificationCenter.default.post(name: Notification.Name.customLabelChanged,
                                        object: nil)
        
        // Now log!
        Logger.log(object: nil, for: "Deleted Timezone Through Swipe")
    }
    
    private lazy var menubarTitleHandler = MenubarTitleProvider(with: DataStore.shared(), eventStore: EventCenter.sharedCenter())
    
    private static let attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key.font: NSFont.monospacedDigitSystemFont(ofSize: 13.0, weight: NSFont.Weight.regular),
                                                                    NSAttributedString.Key.baselineOffset: 0.1]
    
    @objc func updateTime() {
        let store = DataStore.shared()
        
        let menubarCount = store.menubarTimezones()?.count ?? 0
        
        if menubarCount >= 1 || store.shouldDisplay(.showMeetingInMenubar) == true {
            if let status = (NSApplication.shared.delegate as? AppDelegate)?.statusItemForPanel() {
                if store.shouldDisplay(.menubarCompactMode) {
                    status.updateCompactMenubar()
                } else {
                    status.statusItem.button?.attributedTitle = NSAttributedString(string: menubarTitleHandler.titleForMenubar() ?? "",
                                                                                   attributes: ParentPanelController.attributes)
                }
            }
        }
        
        let preferences = store.timezones()
        
        if modernContainerView?.isHidden == false, modernContainerView.currentlyInFocus == false {
            if currentCenterIndexPath != -1, currentCenterIndexPath != timeScrollerOrigin.item {
                // User is currently scrolling, return!
                return
            }
        }
        
        stride(from: 0, to: preferences.count, by: 1).forEach {
            let current = preferences[$0]
            
            if $0 < mainTableView.numberOfRows,
               let cellView = mainTableView.view(atColumn: 0, row: $0, makeIfNecessary: false) as? TimezoneCellView,
               let model = TimezoneData.customObject(from: current)
            {
                if modernContainerView?.isHidden == false, modernContainerView.currentlyInFocus {
                    return
                }
                
                let dataOperation = TimezoneDataOperations(with: model, store: DataStore.shared())
                cellView.time.stringValue = dataOperation.time(with: futureSliderValue)
                cellView.sunriseSetTime.stringValue = dataOperation.formattedSunriseTime(with: futureSliderValue)
                cellView.sunriseSetTime.lineBreakMode = .byClipping
                
                cellView.fullDateText = dataOperation.date(with: futureSliderValue, displayType: .panel)
                cellView.offsetLabel.stringValue = dataOperation.utcOffset(with: futureSliderValue)
                
                cellView.currentLocationIndicator.isHidden = !model.isSystemTimezone
                cellView.sunriseImage.image = model.isSunriseOrSunset ? Themer.shared().sunriseImage() : Themer.shared().sunsetImage()
                cellView.sunriseImage.contentTintColor = model.isSunriseOrSunset ? NSColor.systemYellow : NSColor.systemOrange
                if let note = model.note, !note.isEmpty {
                    cellView.noteLabel.stringValue = note
                } else if let value = TimezoneDataOperations(with: model, store: DataStore.shared()).nextDaylightSavingsTransitionIfAvailable(with: futureSliderValue) {
                    cellView.noteLabel.stringValue = value
                } else {
                    cellView.noteLabel.stringValue = UserDefaultKeys.emptyString
                }
                cellView.layout(with: model)
                // TODO: Update modern slider
            }
        }
    }
    
    @discardableResult
    func showNotesPopover(forRow row: Int, relativeTo _: NSRect, andButton target: NSButton!) -> Bool {
        let defaults = DataStore.shared().timezones()
        
        guard let popover = additionalOptionsPopover else {
            assertionFailure("Data was unexpectedly nil")
            return false
        }
        
        var correctRow = row
        
        target.image = Themer.shared().extraOptionsHighlightedImage()
        
        popover.animates = true
        
        if notePopover == nil {
            notePopover = NotesPopover(nibName: NSNib.Name.notesPopover, bundle: nil)
            popover.behavior = .applicationDefined
            popover.delegate = self
        }
        
        // Found a case where row number was 8 but we had only 2 timezones
        if correctRow >= defaults.count {
            correctRow = defaults.count - 1
        }
        
        let current = defaults[correctRow]
        
        if let model = TimezoneData.customObject(from: current) {
            notePopover?.setDataSource(data: model)
            notePopover?.setRow(row: correctRow)
            notePopover?.set(timezones: defaults)
            
            popover.contentViewController = notePopover
            notePopover?.set(with: popover)
            return true
        }
        
        return false
    }
    
    func dismissRowActions() {
        mainTableView.rowActionsVisible = false
    }
    
    @objc func updateTableContent() {
        mainTableView.reloadData()
    }
    
    @objc private func openPreferencesWindow() {
        (NSApp.delegate as? AppDelegate)?.openPreferencesWindow()
    }
    
    @IBAction func dismissNextEventLabel(_: NSButton) {
        let eventCenter = EventCenter.sharedCenter()
        let now = Date()
        if let events = eventCenter.eventsForDate[NSCalendar.autoupdatingCurrent.startOfDay(for: now)], events.isEmpty == false {
            if let upcomingEvent = eventCenter.nextOccuring(events), let meetingLink = upcomingEvent.meetingURL {
                NSWorkspace.shared.open(meetingLink)
            }
        } else {
            removeUpcomingEventView()
        }
    }
    
    func removeUpcomingEventView() {
        OperationQueue.main.addOperation {
            if self.upcomingEventCollectionView != nil {
                if self.stackView.arrangedSubviews.contains(self.upcomingEventContainerView!), self.upcomingEventContainerView?.isHidden == false {
                    self.upcomingEventContainerView?.isHidden = true
                    UserDefaults.standard.set("NO", forKey: UserDefaultKeys.showUpcomingEventView)
                    Logger.log(object: ["Removed": "YES"], for: "Removed Upcoming Event View")
                }
            }
        }
    }
    
    @IBAction func calendarButtonAction(_ sender: NSButton) {
        if sender.title == interfaceLocalizedString("Click here to start.",
                                             comment: "Button Title for no Calendar access")
        {
            showPermissionsWindow()
        } else {
            retrieveCalendarEvents()
        }
    }
    
    private func showPermissionsWindow() {
        (NSApp.delegate as? AppDelegate)?.openSettingsPermissions()
    }
    
    func retrieveCalendarEvents() {
            PerfLogger.startMarker("Retrieve Calendar Events")
        
        let eventCenter = EventCenter.sharedCenter()
        
        if eventCenter.calendarAccessGranted() {
            fetchCalendarEvents()
        } else if eventCenter.calendarAccessNotDetermined() {
            /* Wait till we get the thumbs up. */
        } else {
            removeUpcomingEventView()
        }
        
            PerfLogger.endMarker("Retrieve Calendar Events")
    }
    
    @IBAction func shareAction(_ sender: NSButton) {
        let copyAllTimes = retrieveAllTimes()
        let pasteboard = NSPasteboard.general
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString(copyAllTimes, forType: .string)
        
        self.window?.contentView?.makeToast("Copied to Clipboard".localized())
    }
    
    @IBAction func toggleKeepOnTop(_ sender: NSButton) {
        (self as? PanelController)?.setPinned(sender.state == .on)
    }

    func refreshKeepOnTopButton() {
        guard let button = keepOnTopButton else { return }
        let isPinned = button.state == .on
        let title = isPinned ? "Unpin Window".localized() : "Keep Window on Top".localized()
        let symbol = isPinned ? "pin.fill" : "pin"
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(configuration)
        let foreground = Themer.shared().mainTextColor()
        button.contentTintColor = foreground.withAlphaComponent(isPinned ? 0.9 : 0.55)
        button.layer?.backgroundColor = isPinned ? foreground.withAlphaComponent(0.16).cgColor : nil
        button.toolTip = button.isEnabled ? title : "Keep Window on Top is available in Menubar Mode".localized()
        button.setAccessibilityLabel(title)
    }

    @IBAction func convertToFloatingWindow(_: NSButton) {
        guard let sharedDelegate = NSApplication.shared.delegate as? AppDelegate
        else {
            assertionFailure("Data was unexpectedly nil")
            return
        }
        
        let showAppInForeground = DataStore.shared().shouldDisplay(ViewType.showAppInForeground)
        
        let inverseSelection = showAppInForeground ? NSNumber(value: 0) : NSNumber(value: 1)
        
        UserDefaults.standard.set(inverseSelection, forKey: UserDefaultKeys.showAppInForeground)
        
        close()
        
        if inverseSelection.isEqual(to: NSNumber(value: 1)) {
            sharedDelegate.setupFloatingWindow(false)
        } else {
            sharedDelegate.setupFloatingWindow(true)
            updateDefaultPreferences()
        }
        
        let mode = inverseSelection.isEqual(to: NSNumber(value: 1)) ? "Floating Mode" : "Menubar Mode"
        
        Logger.log(object: ["displayMode": mode], for: "Clocker Mode")
    }
    
    func showUpcomingEventView() {
        OperationQueue.main.addOperation {
            if let upcomingView = self.upcomingEventContainerView, upcomingView.isHidden {
                self.upcomingEventContainerView?.isHidden = false
                UserDefaults.standard.set("YES", forKey: UserDefaultKeys.showUpcomingEventView)
                Logger.log(object: ["Shown": "YES"], for: "Added Upcoming Event View")
                self.themeChanged()
            }
        }
    }
    
    private func fetchCalendarEvents() {
            PerfLogger.startMarker("Fetch Calendar Events")
        
        let eventCenter = EventCenter.sharedCenter()
        let now = Date()
        
        if let events = eventCenter.eventsForDate[NSCalendar.autoupdatingCurrent.startOfDay(for: now)], events.isEmpty == false {
            OperationQueue.main.addOperation {
                if self.upcomingEventCollectionView != nil,
                   let upcomingEvents = eventCenter.upcomingEventsForDay(events)
                {
                    self.upcomingEventsDataSource?.updateEventsDataSource(upcomingEvents)
                    self.upcomingEventCollectionView.reloadData()
                    return
                }
                
                    PerfLogger.endMarker("Fetch Calendar Events")
            }
        } else {
            if upcomingEventCollectionView != nil {
                upcomingEventsDataSource?.updateEventsDataSource([])
                upcomingEventCollectionView.reloadData()
                return
            }
                PerfLogger.endMarker("Fetch Calendar Events")
        }
    }
    
    // If the popover is displayed, close it
    // Called when preferences are going to be displayed!
    func updatePopoverDisplayState() {
        if notePopover != nil, let isShown = notePopover?.popover?.isShown, isShown {
            notePopover?.popover?.close()
        }
        additionalOptionsPopover = nil
    }
    
    // MARK: Review
    
    @IBAction func actionOnNegativeFeedback(_ sender: NSButton) {
        if sender.title == PanelConstants.notReallyButtonTitle {
            setAnimated(title: PanelConstants.feedbackString,
                        field: leftField,
                        leftTitle: PanelConstants.noThanksTitle,
                        rightTitle: PanelConstants.yesWithQuestionMark)
            
        } else {
            updateReviewView()
            ReviewController.prompted()
            
            if let countryCode = Locale.autoupdatingCurrent.region?.identifier {
                Logger.log(object: ["CurrentCountry": countryCode], for: "Remind Later for Feedback")
            }
        }
    }
    
    @IBAction func actionOnPositiveFeedback(_ sender: NSButton) {
        if sender.title == PanelConstants.yesWithExclamation {
            setAnimated(title: "Would you like to rate us?",
                        field: leftField,
                        leftTitle: PanelConstants.noThanksTitle,
                        rightTitle: "Yes")
        } else if sender.title == PanelConstants.yesWithQuestionMark {
            ReviewController.prompted()
            updateReviewView()
            feedbackWindow = AppFeedbackWindowController.shared()
            feedbackWindow?.appFeedbackWindowDelegate = self
            feedbackWindow?.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            updateReviewView()
            ReviewController.prompt()
        }
    }
    
    private func updateReviewView() {
        reviewView.isHidden = true
        showReviewCell = false
        leftField.stringValue = interfaceLocalizedString("Enjoy using Clocker?",
                                                  comment: "Title asking users if they like the app")
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        
        let styleAttributes = [
            NSAttributedString.Key.paragraphStyle: paragraphStyle,
            NSAttributedString.Key.font: NSFont(name: "Avenir-Light", size: 13)!,
        ]
        leftButton.attributedTitle = NSAttributedString(string: "Not Really", attributes: styleAttributes)
        rightButton.attributedTitle = NSAttributedString(string: "Yes!", attributes: styleAttributes)
    }
    
    private func setAnimated(title: String, field: NSTextField, leftTitle: String, rightTitle: String) {
        if field.stringValue == title {
            return
        }
        
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 1
            context.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeOut)
            leftButton.animator().alphaValue = 0.0
            rightButton.animator().alphaValue = 0.0
        }, completionHandler: {
            field.stringValue = title
            
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 1
                context.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeIn)
                self.runAnimationCompletionBlock(leftTitle, rightTitle)
            }, completionHandler: {})
        })
    }
    
    private func runAnimationCompletionBlock(_ leftButtonTitle: String, _ rightButtonTitle: String) {
        leftButton.animator().alphaValue = 1.0
        rightButton.animator().alphaValue = 1.0
        
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        
        let styleAttributes = [
            NSAttributedString.Key.paragraphStyle: paragraphStyle,
            NSAttributedString.Key.font: NSFont(name: "Avenir-Light", size: 13)!,
        ]
        
        if leftButton.attributedTitle.string == "Not Really" {
            leftButton.animator().attributedTitle = NSAttributedString(string: PanelConstants.noThanksTitle, attributes: styleAttributes)
        }
        
        if rightButton.attributedTitle.string == PanelConstants.yesWithExclamation {
            rightButton.animator().attributedTitle = NSAttributedString(string: "Yes, sure", attributes: styleAttributes)
        }
        
        leftButton.animator().attributedTitle = NSAttributedString(string: leftButtonTitle, attributes: styleAttributes)
        rightButton.animator().attributedTitle = NSAttributedString(string: rightButtonTitle, attributes: styleAttributes)
    }
    
    // MARK: Date Picker + Slider
    
    
    func minutes(from date: Date, other: Date) -> Int {
        return Calendar.current.dateComponents([.minute], from: date, to: other).minute ?? 0
    }
    
    
    @objc func terminateClocker() {
        NSApplication.shared.terminate(nil)
    }
    
    @IBAction func showMoreOptions(_ sender: NSButton) {
        let menuItem = NSMenu(title: "More Options".localized())
        let terminateOption = NSMenuItem(title: "Quit Clocker".localized(),
                                         action: #selector(terminateClocker), keyEquivalent: "")
        let openPreferences = NSMenuItem(title: "Settings".localized(),
                                         action: #selector(openPreferencesWindow), keyEquivalent: "")
        
        let appDisplayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") ?? "Clocker"
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "N/A"
        let longVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") ?? "N/A"
        
        let versionInfo = "\(appDisplayName) \(shortVersion) (\(longVersion))"
        let clockerVersionInfo = NSMenuItem(title: versionInfo, action: nil, keyEquivalent: "")
        clockerVersionInfo.isEnabled = false
        menuItem.addItem(openPreferences)
        menuItem.addItem(NSMenuItem.separator())
        menuItem.addItem(clockerVersionInfo)
        
        menuItem.addItem(NSMenuItem.separator())
        menuItem.addItem(terminateOption)
        NSMenu.popUpContextMenu(menuItem,
                                with: NSApp.currentEvent!,
                                for: sender)
    }
}

extension ParentPanelController: NSPopoverDelegate {
    func popoverShouldClose(_: NSPopover) -> Bool {
        return false
    }
}

extension ParentPanelController: NSSharingServicePickerDelegate {
    func sharingServicePicker(_: NSSharingServicePicker, delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? {
        Logger.log(object: ["Service Title": sharingService.title],
                   for: "Sharing Service Executed")
        return self as? NSSharingServiceDelegate
    }
    
    func sharingServicePicker(_: NSSharingServicePicker, sharingServicesForItems _: [Any], proposedSharingServices proposed: [NSSharingService]) -> [NSSharingService] {
        let themer = Themer.shared()
        let copySharingService = NSSharingService(title: "Copy All Times".localized(),
                                                  image:themer.copyImage(),
                                                  alternateImage: themer.highlightedCopyImage()) { [weak self] in
            guard let strongSelf = self else { return }
            let clipboardCopy = strongSelf.retrieveAllTimes()
            let pasteboard = NSPasteboard.general
            pasteboard.declareTypes([.string], owner: nil)
            pasteboard.setString(clipboardCopy, forType: .string)
        }
        let allowedServices: Set<String> = Set(["Messages", "Notes"])
        let filteredServices = proposed.filter { service in
            allowedServices.contains(service.title)
        }
        
        var newProposedServices: [NSSharingService] = [copySharingService]
        newProposedServices.append(contentsOf: filteredServices)
        return newProposedServices
    }
    
    /// Retrieves all the times from user's added timezones. Times are sorted by date. For eg:
    /// Feb 5
    /// California - 17:17:01
    /// Feb 6
    /// London - 01:17:01
    private func retrieveAllTimes() -> String {
        let store = DataStore.shared()
        let items = datasource?.timezones ?? store.timezones().compactMap { TimezoneData.customObject(from: $0) }
        let sliderValue = datasource?.sliderValue ?? futureSliderValue
        let locale = InterfaceLanguage.panelDateLocale
        var lines: [String] = []
        var previousDate: String?

        for item in items {
            let operations = TimezoneDataOperations(with: item, store: store)
            let date = operations.todaysDate(with: sliderValue, locale: locale)
            if date != previousDate {
                if previousDate != nil { lines.append("") }
                lines.append(date)
                previousDate = date
            }
            lines.append("\(item.formattedTimezoneLabel()) - \(operations.time(with: sliderValue))")
        }

        return lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
    }
}

extension ParentPanelController: AppFeedbackWindowControllerDelegate {
    func appFeedbackWindowWillClose() {
        feedbackWindow = nil
    }
    
    func appFeedbackWindoEntryPoint() -> String {
        return "parent_panel_controller"
    }
}
