// Copyright © 2015–2026 Adrak Studio LLC

import AppKit
import CoreLoggerKit
import Foundation

extension ParentPanelController: NSCollectionViewDataSource {
    func collectionView(_: NSCollectionView, numberOfItemsInSection _: Int) -> Int {
        let futureSliderDayPreference = DataStore.shared().retrieve(key: UserDefaultKeys.futureSliderRange) as? NSNumber ?? 5
        let futureSliderDayRange = (futureSliderDayPreference.intValue + 1)
        return (PanelConstants.modernSliderPointsInADay * futureSliderDayRange * 2) + 1
    }
    
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        guard let item = collectionView.makeItem(withIdentifier: TimeMarkerViewItem.reuseIdentifier, for: indexPath) as? TimeMarkerViewItem else {
            return NSCollectionViewItem()
        }
        item.setup(with: indexPath.item, isOrigin: indexPath == timeScrollerOrigin)
        return item
    }
}

extension ParentPanelController {
    var timeScrollerOrigin: IndexPath {
        IndexPath(item: modernSlider.numberOfItems(inSection: 0) / 2, section: 0)
    }

    func updateTimeScrollerVisibility() {
        let store = DataStore.shared()
        let isHidden = store.timezones().isEmpty || !store.shouldDisplay(.futureSlider)
        modernContainerView?.isHidden = isHidden
        if let locationList = mainTableView.enclosingScrollView?.superview {
            stackView.setCustomSpacing(isHidden ? 0 : 10, after: locationList)
        }
    }

    func centerTimeScroller() {
        guard let modernSlider, modernSlider.numberOfItems(inSection: 0) > 0 else { return }
        closestQuarterTimeRepresentation = findClosestQuarterTimeApproximation()
        currentCenterIndexPath = timeScrollerOrigin.item
        setTimezoneDatasourceSlider(sliderValue: 0)
        modernSlider.scrollToItems(at: [timeScrollerOrigin], scrollPosition: .centeredHorizontally)
        modernSliderLabel.stringValue = "Time Scroller".localized()
        resetModernSliderButton.isHidden = true
        goForwardButton.alphaValue = 0
        goBackwardsButton.alphaValue = 0
    }

    func refreshTimeScrollerLanguage() {
        scrollerPastLabel?.stringValue = "← Past".localized()
        scrollerFutureLabel?.stringValue = "Future →".localized()
        goBackwardsButton?.toolTip = "Navigate 15 mins back".localized()
        goForwardButton?.toolTip = "Navigate 15 mins forward".localized()
        if modernSlider != nil,
           currentCenterIndexPath == -1 || currentCenterIndexPath == timeScrollerOrigin.item {
            modernSliderLabel.stringValue = "Time Scroller".localized()
        }
    }

    func setupModernSliderIfNeccessary() {
        if modernSlider != nil {
            modernSliderLabel.alignment = .center
            
            if #available(OSX 11.0, *) {
                resetModernSliderButton.image = Themer.shared().resetModernSliderImage()
            } else {
                resetModernSliderButton.layer?.backgroundColor = NSColor.lightGray.cgColor
                resetModernSliderButton.layer?.masksToBounds = true
                resetModernSliderButton.layer?.cornerRadius = resetModernSliderButton.frame.width / 2
            }
            
            if let scrollView = modernSlider.superview?.superview as? NSScrollView {
                scrollView.scrollerStyle = NSScroller.Style.overlay
            }
            
            goBackwardsButton.image = Themer.shared().goBackwardsImage()
            goForwardButton.image = Themer.shared().goForwardsImage()
            
            goForwardButton.isContinuous = true
            goBackwardsButton.isContinuous = true
            
            
            modernSlider.wantsLayer = true // Required for animating reset to center
            modernSlider.enclosingScrollView?.scrollerInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
            modernSlider.enclosingScrollView?.backgroundColor = NSColor.clear
            modernSlider.setAccessibility("ModernSlider")
            modernSlider.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self,
                                                   selector: #selector(collectionViewDidScroll(_:)),
                                                   name: NSView.boundsDidChangeNotification,
                                                   object: modernSlider.superview)
            
            centerTimeScroller()
        }
    }
    
    @IBAction func goForward(_: NSButton) {
        navigateModernSliderToSpecificIndex(1)
    }
    
    @IBAction func goBackward(_: NSButton) {
        navigateModernSliderToSpecificIndex(-1)
    }
    
    private func animateButton(_ hidden: Bool) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.5
            context.timingFunction = CAMediaTimingFunction(name: hidden ? CAMediaTimingFunctionName.easeOut : CAMediaTimingFunctionName.easeIn)
            resetModernSliderButton.animator().alphaValue = hidden ? 0.0 : 1.0
        }, completionHandler: { [weak self] in
            guard let strongSelf = self else { return }
            strongSelf.resetModernSliderButton.animator().isHidden = hidden
        })
    }
    
    private func showAccessoryButtonsIfNeccesary(_ hide: Bool) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.5
            context.timingFunction = CAMediaTimingFunction(name: hide ? CAMediaTimingFunctionName.easeOut : CAMediaTimingFunctionName.easeIn)
            goForwardButton.animator().alphaValue = hide ? 0.0 : 1.0
            goBackwardsButton.animator().alphaValue = hide ? 0.0 : 1.0
        }, completionHandler: nil)
    }
    
    @IBAction func resetModernSlider(_: NSButton) {
        closestQuarterTimeRepresentation = findClosestQuarterTimeApproximation()
        modernSliderLabel.stringValue = "Time Scroller".localized()
        if modernSlider != nil {
            let indexPaths: Set<IndexPath> = [timeScrollerOrigin]
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.5
                context.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeIn)
                modernSlider.animator().scrollToItems(at: indexPaths, scrollPosition: .centeredHorizontally)
            }, completionHandler: { [weak self] in
                guard let strongSelf = self else { return }
                strongSelf.animateButton(true)
                strongSelf.showAccessoryButtonsIfNeccesary(true)
            })
        }
    }
    
    private func navigateModernSliderToSpecificIndex(_ index: Int) {
        guard let contentView = modernSlider.superview as? NSClipView else {
            return
        }
        let changedOrigin = contentView.documentVisibleRect.origin
        let newPoint = NSPoint(x: changedOrigin.x + contentView.frame.width / 2, y: changedOrigin.y)
        if let indexPath = modernSlider.indexPathForItem(at: newPoint) {
            let destination = indexPath.item + index
            guard (0..<modernSlider.numberOfItems(inSection: 0)).contains(destination) else { return }
            let destinationIndexPath = IndexPath(item: destination, section: 0)
            modernSlider.scrollToItems(at: [destinationIndexPath], scrollPosition: .centeredHorizontally)
        }
    }
    
    @objc func collectionViewDidScroll(_ notification: NSNotification) {
        guard let contentView = notification.object as? NSClipView else {
            return
        }
        
        let changedOrigin = contentView.documentVisibleRect.origin
        let newPoint = NSPoint(x: changedOrigin.x + contentView.frame.width / 2, y: changedOrigin.y)
        let indexPath = modernSlider.indexPathForItem(at: newPoint)
        if let correctIndexPath = indexPath?.item, currentCenterIndexPath != correctIndexPath {
            showAccessoryButtonsIfNeccesary(false)
            currentCenterIndexPath = correctIndexPath
            let minutesToAdd = setDefaultDateLabel(correctIndexPath)
            setTimezoneDatasourceSlider(sliderValue: minutesToAdd)
            mainTableView.reloadData()
        }
    }
    
    public func findClosestQuarterTimeApproximation() -> Date {
        let defaultParameters = minuteFromCalendar()
        let hourQuarterDate = Calendar.current.nextDate(after: defaultParameters.0,
                                                        matching: DateComponents(minute: defaultParameters.1),
                                                        matchingPolicy: .strict,
                                                        repeatedTimePolicy: .first,
                                                        direction: .forward)!
        return hourQuarterDate
    }
    
    public func setDefaultDateLabel(_ index: Int) -> Int {
        let centerPoint = timeScrollerOrigin.item
        if index >= (centerPoint + 1) {
            let remainder = (index % (centerPoint + 1))
            let nextDate = Calendar.current.date(byAdding: .minute, value: remainder * 15, to: closestQuarterTimeRepresentation ?? Date())!
            modernSliderLabel.stringValue = timezoneFormattedStringRepresentation(nextDate)
            if resetModernSliderButton.isHidden {
                animateButton(false)
            }
            
            return nextDate.minutes(from: Date()) + 1
        } else if index < centerPoint {
            let remainder = centerPoint - index + 1
            let previousDate = Calendar.current.date(byAdding: .minute, value: -1 * remainder * 15, to: closestQuarterTimeRepresentation ?? Date())!
            modernSliderLabel.stringValue = timezoneFormattedStringRepresentation(previousDate)
            if resetModernSliderButton.isHidden {
                animateButton(false)
            }
            return previousDate.minutes(from: Date())
        } else {
            modernSliderLabel.stringValue = "Time Scroller".localized()
            if !resetModernSliderButton.isHidden {
                animateButton(true)
            }
            return 0
        }
    }
    
    private func minuteFromCalendar() -> (Date, Int) {
        let currentDate = Date()
        var minute = Calendar.current.component(.minute, from: currentDate)
        if minute < 15 {
            minute = 15
        } else if minute < 30 {
            minute = 30
        } else if minute < 45 {
            minute = 45
        } else {
            minute = 0
        }
        
        return (currentDate, minute)
    }
    
    private func timezoneFormattedStringRepresentation(_ date: Date) -> String {
        let dateFormatter = DateFormatterManager.dateFormatterWithFormat(with: .none,
                                                                         format: "MMM d HH:mm",
                                                                         timezoneIdentifier: TimeZone.current.identifier,
                                                                         locale: Locale.autoupdatingCurrent)
        return dateFormatter.string(from: date)
    }
}
