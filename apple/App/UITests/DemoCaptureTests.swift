import XCTest

/// Demo footage only: plays the shots of `-demoScript` and saves a PNG after each one.
/// Runs only when TEST_RUNNER_TB_DEMO_OUT (output folder) and TB_DEMO_SCRIPT are set; skipped otherwise.
@MainActor
final class DemoCaptureTests: XCTestCase {
    private func drag(_ app: XCUIApplication, from a: CGFloat, to b: CGFloat) {
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: a))
        top.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: b)))
    }

    func testCaptureEveryShot() throws {
        let env = ProcessInfo.processInfo.environment
        guard let out = env["TB_DEMO_OUT"], let script = env["TB_DEMO_SCRIPT"],
              let count = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: script))) as? [Any])?.count
        else { throw XCTSkip("demo capture not requested") }
        let app = XCUIApplication()
        app.launchArguments = ["-uitest", "-demoScript", script]
        app.launch()
        func snap(_ name: String) {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out).appendingPathComponent("\(name).png"))
        }
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start a session'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 30))
        snap("live-idle-home")
        start.tap()
        let swing = app.buttons["live.simulateSwing"]
        XCTAssertTrue(swing.waitForExistence(timeout: 5))
        snap("live-ready")
        for i in 1...count {
            swing.tap()
            XCTAssertTrue(app.staticTexts["Last shot"].waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 4)
            snap(String(format: "live-shot-%02d", i))
            drag(app, from: 0.75, to: 0.40)
            Thread.sleep(forTimeInterval: 1)
            snap(String(format: "shot-card-%02d", i))
            drag(app, from: 0.40, to: 0.75)
        }
    }
}
