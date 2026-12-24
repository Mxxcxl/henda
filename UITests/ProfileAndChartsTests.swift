import XCTest

/// Nur synthetische Demo-Daten im Simulator; nie auf dem persönlichen iPhone starten.
final class ProfileAndChartsTests: XCTestCase {
    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Diese Tests verwenden nur den Simulator, nie ein persönliches iPhone.")
        #else
        continueAfterFailure = false
        #endif
    }

    private func open(_ route: String, parent: Bool = false, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hendaScreenshotDemo", "-hendaOpen", "henda://" + route]
        if parent { app.launchArguments += ["-hendaProfile", "demo-parent"] }
        app.launchArguments += extra
        app.launch()
        return app
    }

    func testOtherProfileHasNoVitalAgeOrLiveData() {
        let app = open("henda-alter", parent: true)
        let unavailable = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "mindestens 3 der 9 Werte")).firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["Henda-Alter (Schätzung)"].exists)
        XCTAssertFalse(app.staticTexts["Kalenderalter"].exists)
        app.terminate()
        let live = open("live", parent: true)
        XCTAssertTrue(live.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Keine Uhr-Daten für")).firstMatch.waitForExistence(timeout: 20))
    }

    func testChartTouchAndLargeView() {
        let app = open("trends")
        let chart = app.descendants(matching: .any)["chart-interaction"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 20))
        for _ in 0..<4 where !chart.isHittable { app.swipeUp() }
        let readout = app.descendants(matching: .any)["chart-readout"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        let before = readout.label
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(NSPredicate(format: "label != %@", before).evaluate(with: readout), readout.label)
        XCTAssertTrue(readout.label.contains("Recovery:") || readout.label.contains("Strain:"), readout.label)
        let enlarge = app.buttons["Groß anzeigen"].firstMatch
        enlarge.tap()
        XCTAssertTrue(app.buttons["Schließen"].waitForExistence(timeout: 5))
        app.buttons["Schließen"].tap()
    }

    func testNumbersExplainTheirMeaning() {
        let app = open("trends")
        let recovery = app.descendants(matching: .any)["stat-Recovery"].firstMatch
        XCTAssertTrue(recovery.waitForExistence(timeout: 20))
        recovery.tap()
        XCTAssertTrue(app.buttons["Schließen"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Recovery ist Hendas")).firstMatch.exists)
    }

    func testMonthlySummaryAndProfileBoundary() {
        let app = open("rueckblick")
        XCTAssertTrue(app.buttons["Monat"].waitForExistence(timeout: 20))
        app.buttons["Monat"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Schlafdauer")).firstMatch.exists)
        app.terminate()
        let parent = open("rueckblick", parent: true)
        XCTAssertTrue(parent.buttons["Monat"].waitForExistence(timeout: 20))
        XCTAssertFalse(parent.staticTexts["Schlafdauer"].exists)
        XCTAssertFalse(parent.staticTexts["HRV (Fitbit RMSSD)"].exists)
    }

    func testParentHomeShowsBodyValuesAndFood() {
        let app = open("heute", parent: true)
        XCTAssertTrue(app.staticTexts["Körper"].firstMatch.waitForExistence(timeout: 20))
        for title in ["Werte mit Normalbereich", "Blutwerte", "Essen heute"] {
            for _ in 0..<8 where !app.staticTexts[title].exists { app.swipeUp() }
            XCTAssertTrue(app.staticTexts[title].exists, title)
        }
        XCTAssertFalse(app.staticTexts["Letzter Schlaf"].exists)
    }

    /// Nächte aus dem Export einer anderen Person: eigene Schlafseite, eigene Tage, nichts gemischt.
    func testOtherProfileShowsItsOwnNights() {
        let app = open("nacht", parent: true, extra: ["-hendaGuestNights"])
        XCTAssertTrue(app.staticTexts["SCHLAFWERT"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Schlafplaner"].exists)
        for _ in 0..<14 where !app.buttons["Neuen Export einlesen"].exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["Neuen Export einlesen"].exists)
        app.terminate()
        let empty = open("nacht", parent: true)
        XCTAssertTrue(empty.buttons["Export auswählen"].waitForExistence(timeout: 20))
    }

    func testRepeatedProfileSwitchesRemainResponsiveAndIsolated() {
        let app = open("heute")
        let switcher = app.buttons["profile-switcher"].firstMatch
        XCTAssertTrue(switcher.waitForExistence(timeout: 20))
        for _ in 0..<3 {
            switcher.tap()
            app.buttons["Papa (Demo)"].tap()
            XCTAssertTrue(app.staticTexts["Papa (Demo)"].firstMatch.waitForExistence(timeout: 4))
            XCTAssertFalse(app.staticTexts["Erholung"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["stat-Recovery"].exists)
            switcher.tap()
            app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " · iPhone")).firstMatch.tap()
            XCTAssertTrue(app.staticTexts["Erholung"].waitForExistence(timeout: 4))
        }
    }

    func testLongDoctorTextIsReadable() {
        let app = open("arztbericht", parent: true)
        XCTAssertTrue(app.navigationBars["Arztbericht"].waitForExistence(timeout: 20))
        app.swipeUp()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Arztbericht-ohne-Unschärfe"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertFalse(app.staticTexts["Henda-Alter (Schätzung)"].exists)
    }
}
