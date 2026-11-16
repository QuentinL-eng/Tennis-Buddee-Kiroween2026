import XCTest

/// APP-2: taps the controls on every screen with the simulated racket and checks each one does something.
@MainActor
final class TapEverythingTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()
    }

    func tab(_ name: String) { app.tabBars.buttons[name].tap() }

    func testHomeButtons() {
        XCTAssertTrue(app.buttons["Open profile"].waitForExistence(timeout: 30))
        app.buttons["Open profile"].tap()
        XCTAssertTrue(app.navigationBars["Players"].waitForExistence(timeout: 5))
        app.textFields["players.name"].tap()
        app.textFields["players.name"].typeText("Quentin Lynch")
        app.buttons["players.add"].tap()
        XCTAssertTrue(app.staticTexts["Quentin Lynch"].waitForExistence(timeout: 2))
        app.buttons["players.done"].tap()

        app.buttons["View insights"].tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 3))
        tab("Home")
        app.buttons["See all"].tap()
        XCTAssertTrue(app.navigationBars["Sessions"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Simulated racket, connected'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Racket"].waitForExistence(timeout: 3))
    }

    func testStartSessionSwingAndOpenShot() {
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start a session'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        XCTAssertTrue(app.navigationBars["Live"].waitForExistence(timeout: 3))
        let swing = app.buttons["live.simulateSwing"]
        XCTAssertTrue(swing.waitForExistence(timeout: 5))
        swing.tap()
        XCTAssertTrue(app.staticTexts["Last shot"].waitForExistence(timeout: 10))
        app.buttons["live.recenter"].tap()
        app.buttons["live.stop"].tap()
        XCTAssertTrue(app.buttons["live.start"].waitForExistence(timeout: 3))

        tab("Home")
        app.buttons["See all"].tap()
        app.cells.firstMatch.tap()
        XCTAssertTrue(app.buttons["session.more"].waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#1'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["shot.replay"].waitForExistence(timeout: 5))
        app.buttons["shot.replay"].tap()
    }

    func testMatchFlow() {
        XCTAssertTrue(app.tabBars.buttons["Match"].waitForExistence(timeout: 30))
        tab("Match")
        app.buttons["match.start"].tap()
        app.buttons["match.iWon"].tap()
        XCTAssertTrue(app.staticTexts["15"].waitForExistence(timeout: 2))
        app.buttons["match.theyWon"].tap()
        app.buttons["match.undo"].tap()
        app.buttons["match.tap1"].tap()
        XCTAssertTrue(app.staticTexts["30"].waitForExistence(timeout: 2))
        app.buttons["match.end"].tap()
        app.buttons["End and save"].tap()
        XCTAssertTrue(app.staticTexts["Past matches"].waitForExistence(timeout: 3))
    }

    func testRacketTools() {
        XCTAssertTrue(app.tabBars.buttons["Racket"].waitForExistence(timeout: 30))
        tab("Racket")
        XCTAssertTrue(app.buttons["racket.disconnect"].waitForExistence(timeout: 5))
        app.buttons["racket.simSwing"].tap()
        let crash = app.buttons["racket.crashLog"]
        for _ in 0..<4 where !crash.isHittable { app.swipeUp() }
        crash.tap()
        XCTAssertTrue(app.staticTexts["No crash recorded."].waitForExistence(timeout: 3))
        for _ in 0..<4 where !app.buttons["racket.taps"].isHittable { app.swipeDown() }
        app.buttons["racket.taps"].tap()
        app.buttons["taps.sim2"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH '2 taps'")).firstMatch
            .waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["racket.calibrate"].tap()
        app.buttons["cal.start"].tap()
        XCTAssertTrue(app.buttons["cal.redo"].waitForExistence(timeout: 8))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["racket.record"].tap()
        app.buttons["rec.start"].tap()
        sleep(1)
        app.buttons["rec.stop"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'rec_'")).firstMatch
            .waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<4 where !app.buttons["racket.disconnect"].isHittable { app.swipeDown() }
        app.buttons["racket.disconnect"].tap()
        XCTAssertTrue(app.buttons["racket.connect"].waitForExistence(timeout: 3))
        app.buttons["racket.connect"].tap()
        XCTAssertTrue(app.buttons["racket.disconnect"].waitForExistence(timeout: 5))
    }
}
