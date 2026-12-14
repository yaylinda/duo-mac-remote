import XCTest

final class PracticeTests: XCTestCase {
  @MainActor func testPracticeSession() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-demoDesktop"]
    app.launch()
    XCTAssertTrue(app.buttons["Keys"].waitForExistence(timeout: 8))
    app.buttons["Keys"].tap()
    app.buttons["q"].tap()
    XCTAssertTrue(app.staticTexts["Sunriseq"].waitForExistence(timeout: 3))
    app.buttons["Pad"].tap()
    app.buttons["Right click"].tap()
    app.buttons["Media"].tap()
    app.buttons["Next track"].tap()
    XCTAssertTrue(app.staticTexts["Daybreak"].waitForExistence(timeout: 3))
    app.buttons["End"].tap()
    XCTAssertTrue(app.staticTexts["Macs"].waitForExistence(timeout: 3))
  }
}
