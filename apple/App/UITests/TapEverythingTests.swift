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
    func title(_ text: String) -> XCUIElement { app.staticTexts[text] }
    func any(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    func back() { app.buttons["nav.back"].firstMatch.tap() }
    func scrollTo(_ e: XCUIElement) { for _ in 0..<6 where !e.isHittable { app.swipeUp() } }

    func testHomeButtons() {
        XCTAssertTrue(app.buttons["Open profile"].waitForExistence(timeout: 30))
        app.buttons["Open profile"].tap()
        XCTAssertTrue(app.textFields["players.name"].waitForExistence(timeout: 5))
        app.textFields["players.name"].tap()
        app.textFields["players.name"].typeText("Quentin Lynch")
        app.buttons["players.add"].tap()
        XCTAssertTrue(app.staticTexts["Quentin Lynch"].waitForExistence(timeout: 2))
        app.buttons["players.done"].tap()

        app.buttons["View insights"].tap()
        XCTAssertTrue(app.buttons["chip.All"].waitForExistence(timeout: 3))
        tab("Home")
        app.buttons["See all"].tap()
        XCTAssertTrue(title("Sessions").waitForExistence(timeout: 3))
        back()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Simulated racket, connected'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["racket.disconnect"].waitForExistence(timeout: 5))
    }

    func testStartSessionSwingAndOpenShot() {
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start a session'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        start.tap()
        let swing = app.buttons["live.simulateSwing"]
        XCTAssertTrue(swing.waitForExistence(timeout: 5))
        swing.tap()
        XCTAssertTrue(title("Last shot").waitForExistence(timeout: 10))
        app.buttons["live.recenter"].tap()
        let stop = app.buttons["live.stop"]
        scrollTo(stop)
        stop.tap()
        XCTAssertTrue(app.buttons["live.start"].waitForExistence(timeout: 3))

        tab("Insights")
        XCTAssertTrue(title("Swing speed through a session").exists || any(containing: "land").waitForExistence(timeout: 5))

        tab("Home")
        app.buttons["See all"].tap()
        app.buttons["history.session"].firstMatch.tap()
        XCTAssertTrue(app.buttons["session.more"].waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '#1'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["shot.replay"].waitForExistence(timeout: 5))
        app.buttons["shot.replay"].tap()
    }

    func testMatchFlow() {
        XCTAssertTrue(app.tabBars.buttons["Match"].waitForExistence(timeout: 30))
        tab("Match")
        app.buttons["chip.1 set"].tap()
        let start = app.buttons["match.start"]
        scrollTo(start)
        start.tap()
        app.buttons["match.iWon"].tap()
        XCTAssertTrue(any(containing: "15").waitForExistence(timeout: 2))
        app.buttons["match.theyWon"].tap()
        app.buttons["match.undo"].tap()
        let tap1 = app.buttons["match.tapFace"]
        scrollTo(tap1)
        tap1.tap()
        XCTAssertTrue(any(containing: "30").waitForExistence(timeout: 2))
        app.buttons["match.end"].tap()
        app.buttons["End and save"].tap()
        XCTAssertTrue(title("Past matches").waitForExistence(timeout: 3))
    }

    /// CO-6: every coach button opens the coach. The Dev build has no on-device model, so the coach shows its
    /// setup card, whose button leads to Settings > Coach.
    func testCoachButtons() {
        let homeCoach = app.buttons["home.coach"]
        XCTAssertTrue(homeCoach.waitForExistence(timeout: 30))
        homeCoach.tap()
        XCTAssertTrue(app.buttons["coach.close"].waitForExistence(timeout: 5))
        app.buttons["coach.close"].tap()

        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start a session'")).firstMatch
        start.tap()
        app.buttons["live.simulateSwing"].tap()
        let askShot = app.buttons["shot.askCoach"]
        XCTAssertTrue(askShot.waitForExistence(timeout: 10))
        scrollTo(askShot)
        askShot.tap()
        XCTAssertTrue(app.buttons["coach.close"].waitForExistence(timeout: 5))
        app.buttons["coach.close"].tap()

        tab("Insights")
        XCTAssertTrue(app.buttons["insights.askCoach"].waitForExistence(timeout: 5))
        app.buttons["insights.askCoach"].tap()
        let open = app.buttons["coach.openSettings"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        XCTAssertTrue(app.textFields["coach.server"].waitForExistence(timeout: 5))
        back()
        app.buttons["settings.coach"].tap()
        XCTAssertTrue(app.textFields["coach.server"].waitForExistence(timeout: 5))
        // CQ-1: the player level picker changes the level line under it
        let level = app.segmentedControls["coach.level"]
        XCTAssertTrue(level.waitForExistence(timeout: 5))
        level.buttons["New"].tap()
        XCTAssertTrue(app.staticTexts["New to tennis"].waitForExistence(timeout: 3))
        level.buttons["Pro"].tap()
        XCTAssertTrue(app.staticTexts["Advanced or pro"].waitForExistence(timeout: 3))
    }

    func testSettingsTools() {
        // Relaunch so the app is definitely running regardless of which test ran before.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 30))
        tab("Settings")
        app.buttons["settings.racket"].tap()
        XCTAssertTrue(app.buttons["racket.disconnect"].waitForExistence(timeout: 5))
        app.buttons["racket.simSwing"].tap()
        let crash = app.buttons["racket.crashLog"]
        scrollTo(crash)
        crash.tap()
        XCTAssertTrue(any(containing: "No crash recorded.").waitForExistence(timeout: 3))
        back()
        // Wait for the Settings list to reappear after the navigation pop, then scroll to the row.
        XCTAssertTrue(app.buttons["settings.racket"].waitForExistence(timeout: 5))
        scrollTo(app.buttons["settings.taps"])
        app.buttons["settings.taps"].tap()
        app.buttons["taps.simFace"].tap()
        XCTAssertTrue(title("2 taps").waitForExistence(timeout: 3))
        back()

        app.buttons["settings.calibrate"].tap()
        app.buttons["cal.start"].tap()
        XCTAssertTrue(app.buttons["cal.redo"].waitForExistence(timeout: 8))
        back()

        app.buttons["settings.recordings"].tap()
        app.buttons["rec.start"].tap()
        sleep(1)
        app.buttons["rec.stop"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'rec_'")).firstMatch
            .waitForExistence(timeout: 3))
        back()

        app.buttons["settings.players"].tap()
        XCTAssertTrue(app.buttons["players.done"].waitForExistence(timeout: 3))
        app.buttons["players.done"].tap()

        app.buttons["settings.racket"].tap()
        app.buttons["racket.disconnect"].tap()
        XCTAssertTrue(app.buttons["racket.connect"].waitForExistence(timeout: 3))
        app.buttons["racket.connect"].tap()
        XCTAssertTrue(app.buttons["racket.disconnect"].waitForExistence(timeout: 5))
    }
    /// DR-2: the drill target setting changes and clears.
    func testDrillTargetSetting() {
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 30))
        tab("Settings")
        let value = app.staticTexts["settings.drillTargetValue"]
        scrollTo(value)
        XCTAssertEqual(value.label, "Each drill's own target")
        app.steppers["settings.drillTarget"].buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["31 counted hits"].waitForExistence(timeout: 3))
        let reset = app.buttons["settings.drillTargetDefault"]
        scrollTo(reset)
        reset.tap()
        XCTAssertTrue(app.staticTexts["Each drill's own target"].waitForExistence(timeout: 3))
    }
    // MARK: Daily challenge (DC-2). The -uitest-daily flag shortens the target to 2 counted hits.
    func testDailyChallengeCardStartDoneAndBlockedStart() {
        relaunch(with: "-uitest-daily")
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 30))

        // Blocked first: with a session already running, Start is disabled with the hint (DC-2).
        let startSession = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start a session'")).firstMatch
        XCTAssertTrue(startSession.waitForExistence(timeout: 10))
        scrollTo(startSession)
        startSession.tap()
        XCTAssertTrue(app.buttons["live.simulateSwing"].waitForExistence(timeout: 10))
        tab("Home")
        let dailyStart = app.buttons["home.dailyStart"]
        scrollTo(dailyStart)
        XCTAssertTrue(app.staticTexts["home.dailyBlocked"].waitForExistence(timeout: 5))
        XCTAssertFalse(dailyStart.isEnabled)

        // End that session, then start today's challenge from the card.
        tab("Live")
        scrollTo(app.buttons["live.stop"])
        app.buttons["live.stop"].tap()
        XCTAssertTrue(app.buttons["live.start"].waitForExistence(timeout: 5))
        tab("Home")
        XCTAssertTrue(dailyStart.waitForExistence(timeout: 5))
        XCTAssertTrue(dailyStart.isEnabled)
        snap("daily-1-home-card")
        dailyStart.tap()

        // Live with the 3-second countdown, then swings (the short target makes 2 counted hits enough).
        let countdown = app.staticTexts["live.drillCountdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 30))
        let progress = app.staticTexts["live.drillProgress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 40))
        for _ in 0..<40 {
            app.buttons["live.simulateSwing"].tap()
            if app.buttons["live.endDrill"].label == "Finish drill" { break }
        }
        snap("daily-2-challenge-run")
        app.buttons["live.endDrill"].tap()
        // The challenge share card appears (not the plain drill result card) (DC-5).
        XCTAssertTrue(app.buttons["live.challengeShare"].waitForExistence(timeout: 10))
        snap("daily-3-share-card")
        tab("Home")
        scrollTo(app.staticTexts["home.dailyDone"])
        XCTAssertTrue(app.staticTexts["home.dailyDone"].waitForExistence(timeout: 10))
        snap("daily-3-done")
        tab("Live")
        scrollTo(app.buttons["live.stop"])
        app.buttons["live.stop"].tap()
        XCTAssertTrue(app.buttons["live.start"].waitForExistence(timeout: 5))
    }

    func relaunch(with flag: String) {
        app.terminate()
        app.launchArguments = ["-uitest", flag]
        app.launch()
    }
    /// Saves a screenshot to the test report and to /tmp/drill-shots so it can be looked at.
    func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        try? FileManager.default.createDirectory(atPath: "/tmp/drill-shots", withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/drill-shots/\(name).png"))
    }
    func swingAndWait(_ countText: String) {
        app.buttons["live.simulateSwing"].tap()
        XCTAssertTrue(app.staticTexts[countText].waitForExistence(timeout: 10), "expected \(countText)")
    }
    func testDrillCountdownProgressAndPassedResult() {
        relaunch(with: "-uitest-drill")
        let countdown = app.staticTexts["live.drillCountdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 30))
        snap("1-countdown")
        app.buttons["live.simulateSwing"].tap()  // during the countdown: saved, not counted
        XCTAssertTrue(app.staticTexts["live.drillCountdown"].exists)
        let progress = app.staticTexts["live.drillProgress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 40))
        XCTAssertEqual(progress.label, "0 of 3")
        snap("2-active")
        swingAndWait("1 of 3")
        swingAndWait("2 of 3")
        snap("3-two-hits")
        app.buttons["live.simulateSwing"].tap()
        XCTAssertTrue(app.staticTexts["Passed: 3 of 3"].waitForExistence(timeout: 10))
        snap("4-done")
        app.buttons["live.endDrill"].tap()
        let result = app.staticTexts["live.drillResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "Passed: 3 of 3")
        XCTAssertTrue(app.staticTexts["Your own target."].exists)
        snap("5-result")
        app.buttons["live.drillResultDone"].tap()
        XCTAssertFalse(app.staticTexts["live.drillResult"].exists)
    }
    func testSweetSpotDrillWithNoAudioIsNoDataNotAFail() {
        relaunch(with: "-uitest-drill-sweet")
        XCTAssertTrue(app.staticTexts["live.drillProgress"].waitForExistence(timeout: 30))
        app.buttons["live.simulateSwing"].tap()
        XCTAssertTrue(app.staticTexts["Last shot"].waitForExistence(timeout: 10))
        app.buttons["live.endDrill"].tap()
        let result = app.staticTexts["live.drillResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, "No sweet-spot data")
        snap("6-no-data")
    }
    /// DR-6: nothing shows with no sessions; after one saved session the bests appear.
    func testPersonalBestsAppearAfterASession() {
        // Relaunch so the simulator is in a clean state regardless of which test ran before.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Insights"].waitForExistence(timeout: 30))
        tab("Insights")
        XCTAssertTrue(app.buttons["insights.askCoach"].waitForExistence(timeout: 5))
        XCTAssertFalse(title("Personal bests").exists)
        tab("Live")
        app.buttons["live.start"].tap()
        app.buttons["live.simulateSwing"].tap()
        XCTAssertTrue(app.staticTexts["Last shot"].waitForExistence(timeout: 10))
        app.buttons["live.stop"].tap()
        tab("Insights")
        XCTAssertTrue(title("Personal bests").waitForExistence(timeout: 10))
        XCTAssertTrue(any(containing: "Current streak").exists)
        XCTAssertTrue(any(containing: "1 day").exists)
        app.swipeUp()
        app.swipeUp()
        snap("7-personal-bests")
    }
    /// DR-5: finishing a session offers a recap image with a share button; Dismiss removes it.
    func testRecapCardAfterFinishingASession() {
        XCTAssertTrue(app.tabBars.buttons["Live"].waitForExistence(timeout: 30))
        tab("Live")
        app.buttons["live.start"].tap()
        app.buttons["live.simulateSwing"].tap()
        XCTAssertTrue(app.staticTexts["Last shot"].waitForExistence(timeout: 10))
        app.buttons["live.stop"].tap()
        let image = app.descendants(matching: .any)["live.recapImage"]
        let found = image.waitForExistence(timeout: 20)
        snap("8-recap-card")
        XCTAssertTrue(found)
        XCTAssertTrue(app.buttons["live.recapShare"].exists)
        app.buttons["live.recapDismiss"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["live.recapImage"].exists)
    }
}
