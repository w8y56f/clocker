// Copyright © 2015–2026 Adrak Studio LLC

import XCTest

class AboutUsTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        super.setUp()

        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments.append(CLUITestingLaunchArgument) // To configure Firebase in AppDelegate
        app.launch()

        if app.tables["FloatingTableView"].exists {
            app.tapMenubarIcon()
            app.buttons["FloatingPin"].click()
        }
    }

    private func tapAboutTab() {
        let aboutTab = app.toolbars.buttons.element(boundBy: 4)
        aboutTab.click()
    }

    func testShowsVersionAndCredits() {
        app.tapMenubarIcon()
        app.buttons["Preferences"].click()
        tapAboutTab()

        XCTAssertTrue(app.staticTexts["ClockerVersion"].exists)
        XCTAssertTrue(app.staticTexts["Powered by Stone Wang"].exists)
        XCTAssertTrue(app.buttons["Forked from Clocker by Abhishek Banthia"].exists)
        XCTAssertFalse(app.checkBoxes["ClockerPrivateFeedback"].exists)
    }
}
