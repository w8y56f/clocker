// Copyright © 2015–2026 Adrak Studio LLC

import CoreModelKit
import XCTest

@testable import Clocker

class AppDelegateTests: XCTestCase {
    func testStatusItemIsInitialized() throws {
        let subject = NSApplication.shared.delegate as? AppDelegate
        let statusHandler = subject?.statusItemForPanel()
        XCTAssertNotNil(EventCenter.sharedCenter)
        XCTAssertNotNil(statusHandler)
    }

    func testDockMenu() throws {
        let subject = NSApplication.shared.delegate as? AppDelegate
        let dockMenu = subject?.applicationDockMenu(NSApplication.shared)
        let items = dockMenu?.items ?? []

        XCTAssertEqual(dockMenu?.title, "Quick Access")
        XCTAssertEqual(items.first?.title, "Toggle Panel")
        XCTAssertEqual(items[1].title, "Settings")
        XCTAssertEqual(items[1].keyEquivalent, ",")
        XCTAssertEqual(items.count, 2)

        // Test selections
        XCTAssertEqual(items.first?.action, #selector(AppDelegate.togglePanel(_:)))

        items.forEach { menuItem in
            XCTAssertTrue(menuItem.isEnabled)
        }
    }

    func testSetupMenubarTimer() {
        let subject = NSApplication.shared.delegate as? AppDelegate

        let statusItemHandler = subject?.statusItemForPanel()
        XCTAssertEqual(statusItemHandler?.statusItem.autosaveName, NSStatusItem.AutosaveName("ClockerStatusItem"))
    }

    func testFloatingWindow() {
        let subject = NSApplication.shared.delegate as? AppDelegate
        let previousWindows = NSApplication.shared.windows
        XCTAssertTrue(previousWindows.count >= 1) // Only the status bar window should be present

        subject?.setupFloatingWindow(true)

        let floatingWindow = NSApplication.shared.windows.first { window in
            if (window.windowController as? FloatingWindowController) != nil {
                return true
            }
            return false
        }

        XCTAssertNotNil(floatingWindow)
        XCTAssertEqual(floatingWindow?.windowController?.windowFrameAutosaveName, NSWindow.FrameAutosaveName("FloatingWindowAutoSave"))

        subject?.setupFloatingWindow(false)

        let closedFloatingWindow = NSApplication.shared.windows.first { window in
            if (window.windowController as? FloatingWindowController) != nil {
                return true
            }
            return false
        }

        XCTAssertNotNil(closedFloatingWindow)
    }

    func testDockIconFollowsSettingsWindow() {
        let subject = NSApplication.shared.delegate as? AppDelegate
        XCTAssertEqual(NSApp.activationPolicy(), .accessory)

        subject?.openPreferencesWindow()
        let settings = NSApp.windows.first { $0.windowController is OneWindowController }
        XCTAssertEqual(settings?.isVisible, true)
        XCTAssertEqual(NSApp.activationPolicy(), .regular)

        settings?.performClose(nil)
        XCTAssertEqual(NSApp.activationPolicy(), .accessory)
    }

    func testSettingsWindowKeepsItsSizeAcrossTabs() throws {
        let delegate = try XCTUnwrap(NSApp.delegate as? AppDelegate)
        let originalLanguage = InterfaceLanguage.selected
        defer { originalLanguage.save() }

        delegate.openPreferencesWindow()
        let window = try XCTUnwrap(NSApp.windows.first { $0.windowController is OneWindowController })
        let tabs = try XCTUnwrap(window.contentViewController as? CenteredTabViewController)
        let originalTab = tabs.selectedTabViewItemIndex
        defer {
            tabs.selectedTabViewItemIndex = originalTab
            window.performClose(nil)
        }

        func settle() {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
            window.contentView?.layoutSubtreeIfNeeded()
        }

        settle()
        let expected = window.frame.size

        func checkSize(_ context: String) {
            XCTAssertEqual(window.frame.size, expected, context)
            XCTAssertEqual(window.contentView?.bounds.size, NSSize(width: 635, height: 556), context)
        }

        for language in [InterfaceLanguage.english, .simplifiedChinese] {
            language.save()
            for index in [0, 1, 2, 3, 4, 1, 0] {
                tabs.selectedTabViewItemIndex = index
                checkSize("\(language.rawValue) tab \(index) immediately")
                settle()
                checkSize("\(language.rawValue) tab \(index) after layout")

                if let appearance = tabs.tabViewItems[index].viewController as? AppearanceViewController {
                    for subpage in [1, 0] {
                        appearance.appearanceTab.selectTabViewItem(at: subpage)
                        settle()
                        checkSize("\(language.rawValue) Appearance subpage \(subpage)")
                        let controls: [NSView]
                        if subpage == 0 {
                            controls = [appearance.timeFormat, try XCTUnwrap(appearance.previewPanelTableView.enclosingScrollView)]
                        } else {
                            controls = [appearance.syncSegementedControl]
                        }
                        for control in controls {
                            XCTAssertFalse(control.isHiddenOrHasHiddenAncestor)
                            XCTAssertFalse(control.visibleRect.isEmpty)
                            XCTAssertTrue(control.visibleRect.contains(control.bounds))
                        }
                    }
                }
            }

            window.performClose(nil)
            delegate.openPreferencesWindow()
            settle()
            checkSize("\(language.rawValue) after reopening")
        }
    }

    func testMenubarInvalidationToIcon() {
        let subject = NSApplication.shared.delegate as? AppDelegate
        subject?.invalidateMenubarTimer(true)
        let statusItemHandler = subject?.statusItemForPanel()
        XCTAssertEqual(statusItemHandler?.statusItem.button?.subviews, [])
        XCTAssertEqual(statusItemHandler?.statusItem.button?.title, UserDefaultKeys.emptyString)
        XCTAssertEqual(statusItemHandler?.statusItem.button?.image?.name(), "LightModeIcon")
        XCTAssertEqual(statusItemHandler?.statusItem.button?.imagePosition, .imageOnly)
        XCTAssertEqual(statusItemHandler?.statusItem.button?.toolTip, "Clocker")
    }

    func testCompactModeMenubarSetup() {
        let subject = NSApplication.shared.delegate as? AppDelegate
        let olderTimezones = DataStore.shared().timezones()

        let timezone1 = TimezoneData()
        timezone1.timezoneID = TimeZone.autoupdatingCurrent.identifier
        timezone1.formattedAddress = "MenubarTimezone"
        timezone1.isFavourite = 1
        // Encode it in UserDefaults
        guard let encodedTimezone = NSKeyedArchiver.clocker_archive(with: timezone1) else {
            return
        }
        DataStore.shared().setTimezones([encodedTimezone])

        subject?.setupMenubarTimer()
        let statusItemHandler = subject?.statusItemForPanel()
        XCTAssertNotNil(statusItemHandler?.statusItem.button) // This won't be nil for compact mode

        DataStore.shared().setTimezones(olderTimezones)
    }

    func testStandardModeMenubarSetup() {
        let olderTimezones = DataStore.shared().timezones()
        UserDefaults.standard.set(1, forKey: UserDefaultKeys.menubarCompactMode) // Set the menubar mode to standard

        let subject = NSApplication.shared.delegate as? AppDelegate
        let statusItemHandler = subject?.statusItemForPanel()
        subject?.setupMenubarTimer()

        if olderTimezones.isEmpty {
            XCTAssertEqual(statusItemHandler?.statusItem.button?.image?.name(), "LightModeIcon")
        } else {
            XCTAssertTrue(statusItemHandler?.statusItem.button?.title != nil)
        }

        let timezone1 = TimezoneData()
        timezone1.timezoneID = TimeZone.autoupdatingCurrent.identifier
        timezone1.formattedAddress = "MenubarTimezone"
        timezone1.isFavourite = 1
        // Encode it in UserDefaults
        guard let encodedTimezone = NSKeyedArchiver.clocker_archive(with: timezone1) else {
            return
        }
        DataStore.shared().setTimezones([encodedTimezone])

        subject?.setupMenubarTimer()

        XCTAssertEqual(subject?.statusItemForPanel().statusItem.button?.subviews.isEmpty, true) // This will be nil for standard mode

        UserDefaults.standard.set(0, forKey: UserDefaultKeys.menubarCompactMode) // Set the menubar mode back to compact
    }
}
