import XCTest

final class ZamanUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launchEnvironment["UITESTING"] = "1"
        app.launch()
        app.activate()
        app.typeKey(",", modifierFlags: .command)
    }

    override func tearDownWithError() throws {
        app.terminate()
        app = nil
    }

    private var window: XCUIElement {
        let result = app.windows.firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        return result
    }

    private func loginToggle() -> XCUIElement {
        let toggle = app.checkBoxes["Launch at Login"]
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<5 {
            if toggle.isHittable { break }
            if scrollView.exists { scrollView.swipeUp() }
        }
        return toggle
    }

    func testFixtureShowsPrayerTimesAndRefresh() throws {
        let view = window
        XCTAssertTrue(view.staticTexts["Zaman"].exists)
        for prayer in ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"] {
            let row = view.descendants(matching: .any)["prayer-row-\(prayer.lowercased())"]
            XCTAssertTrue(row.waitForExistence(timeout: 2), "Missing \(prayer)")
            let rowText = row.value as? String ?? row.label
            XCTAssertTrue(rowText.contains(prayer), "Wrong row content for \(prayer)")
        }
        let refresh = view.buttons["Refresh prayer times"]
        XCTAssertTrue(refresh.exists)
        XCTAssertTrue(refresh.isEnabled)
        let attachment = XCTAttachment(screenshot: view.screenshot())
        attachment.name = "Fixture popover"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSettingsExposeLocationCalculationAndLoginControls() throws {
        let view = window
        let settings = view.buttons["Open settings"]
        XCTAssertTrue(settings.exists)
        settings.click()

        XCTAssertTrue(app.staticTexts["Location"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.radioButtons["Automatic"].exists)
        XCTAssertTrue(app.radioButtons["Fixed"].exists)
        XCTAssertTrue(app.textFields["Search city"].exists)
        XCTAssertTrue(app.staticTexts["Prayer calculation"].exists)
        XCTAssertTrue(app.staticTexts["Iqama offsets are personal estimates (minutes)"].exists)
        let login = loginToggle()
        XCTAssertTrue(login.waitForExistence(timeout: 2))
        XCTAssertTrue(login.isHittable)
        let attachment = XCTAttachment(screenshot: app.sheets.firstMatch.screenshot())
        attachment.name = "Fixture settings"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testLocationModeCanBeChangedAndSearchIsKeyboardReachable() throws {
        let view = window
        view.buttons["Open settings"].click()
        let fixed = app.radioButtons["Fixed"]
        XCTAssertTrue(fixed.waitForExistence(timeout: 2))
        fixed.click()
        let search = app.textFields["Search city"]
        XCTAssertTrue(search.exists)
        search.click()
        search.typeText("Tokyo")
        XCTAssertTrue(search.value as? String == "Tokyo")
    }
}
