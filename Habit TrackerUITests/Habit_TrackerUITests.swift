//
//  Habit_TrackerUITests.swift
//  Habit TrackerUITests
//
//  Created by John Fuller on 11/20/25.
//

import XCTest

final class Habit_TrackerUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // The app must reach either onboarding or the existing user's home screen.
        let skip = app.buttons["Skip"]
        let settings = app.buttons["Settings"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10) || settings.waitForExistence(timeout: 10))
    }

    @MainActor
    func testCreateListFromBrowserAndReminderForm() throws {
        let app = XCUIApplication()
        app.launch()
        if app.buttons["Skip"].waitForExistence(timeout: 3) { app.buttons["Skip"].tap() }
        let habitName = "List creation UI test"
        let habitCard = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", habitName)).firstMatch
        if !habitCard.exists {
            XCTAssertTrue(app.buttons["Add Habit"].waitForExistence(timeout: 10))
            app.buttons["Add Habit"].tap()
            app.textFields["Habit name"].tap()
            app.textFields["Habit name"].typeText(habitName)
            app.buttons["Save"].tap()
        }
        XCTAssertTrue(habitCard.waitForExistence(timeout: 10))
        habitCard.tap()
        app.buttons["Add Reminders"].tap()
        let menu = app.buttons["reminderListMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        app.buttons["New List…"].tap()
        XCTAssertTrue(app.navigationBars["New List"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Create List"].isEnabled)
        let firstName = "UI browser list \(UUID().uuidString.prefix(6))"
        app.textFields["List name"].tap()
        app.textFields["List name"].typeText(firstName)
        app.buttons["Create List"].tap()
        XCTAssertTrue(app.staticTexts[firstName].waitForExistence(timeout: 10))
        app.buttons["New Reminder"].tap()
        XCTAssertTrue(app.navigationBars["New Reminder"].waitForExistence(timeout: 5))
        app.textFields["Title"].tap()
        app.textFields["Title"].typeText("Preserved reminder draft")
        app.buttons["New List…"].tap()
        let secondName = "UI reminder list \(UUID().uuidString.prefix(6))"
        app.textFields["List name"].tap()
        app.textFields["List name"].typeText(secondName)
        app.buttons["Create List"].tap()
        XCTAssertTrue(app.navigationBars["New Reminder"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["Title"].value as? String, "Preserved reminder draft")
        XCTAssertTrue(app.staticTexts[secondName].exists)
        app.navigationBars["New Reminder"].buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Add Reminders"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts[secondName].exists)
        XCTAssertTrue(app.staticTexts["Preserved reminder draft"].exists)
    }

    @MainActor
    func testLaunchPerformance() throws {
        // This measures how long it takes to launch your application.
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
