import XCTest

/// Zoomen, Wischen und Antippen mit echten Gesten – nur im Simulator, nur mit erfundenen Demo-Daten.
final class GestureTests: XCTestCase {
    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Diese Tests verwenden nur den Simulator, nie ein persönliches iPhone.")
        #else
        continueAfterFailure = false
        #endif
    }

    private func open(_ route: String, parent: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hendaScreenshotDemo", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-hendaOpen", "henda://" + route]
        if parent { app.launchArguments += ["-hendaProfile", "demo-parent"] }
        app.launch()
        return app
    }

    /// Bild als Anhang und, wenn ein Ordner genannt ist, auch dorthin.
    private func shot(_ app: XCUIApplication, _ name: String) {
        let picture = app.screenshot()
        let attachment = XCTAttachment(screenshot: picture)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let folder = ProcessInfo.processInfo.environment["HENDA_BILDER"] {
            try? picture.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
        }
    }

    func testNightPinchZoomsWhereTheFingersAre() {
        let app = open("schlafnacht")
        let lanes = app.descendants(matching: .any)["Schlafphasen"].firstMatch
        XCTAssertTrue(lanes.waitForExistence(timeout: 20))
        let whole = app.buttons["Ganze Nacht"]
        XCTAssertFalse(whole.exists)
        lanes.pinch(withScale: 3, velocity: 3)
        XCTAssertTrue(whole.waitForExistence(timeout: 3), "Aufziehen vergrößert")
        shot(app, "t-nacht-zoom")
        lanes.swipeLeft()
        XCTAssertTrue(whole.exists, "Wischen verschiebt nur")
        whole.tap()
        XCTAssertTrue(whole.waitForNonExistence(timeout: 3), "Zurück zur ganzen Nacht")
        lanes.doubleTap()
        XCTAssertTrue(whole.waitForExistence(timeout: 3), "Doppeltipp vergrößert")
    }

    /// Beim Scrollen über ein Diagramm darf die Markierung nicht mitwandern.
    func testScrollingAcrossAChartKeepsItStill() {
        let app = open("trends")
        let chart = app.descendants(matching: .any)["chart-interaction"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 20))
        let readout = app.descendants(matching: .any)["chart-readout"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        let before = readout.label
        let from = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        from.press(forDuration: 0.03, thenDragTo: from.withOffset(CGVector(dx: 45, dy: -170)))
        XCTAssertEqual(readout.label, before, "Hochwischen mit leichtem Bogen verschiebt nichts")
        app.swipeDown()
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).press(forDuration: 0.03, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
        XCTAssertNotEqual(readout.label, before, "Seitlich ziehen liest andere Tage ab")
    }

    func testEnlargedChartIsNotEmpty() {
        let app = open("trends")
        let enlarge = app.buttons["Groß anzeigen"].firstMatch
        XCTAssertTrue(enlarge.waitForExistence(timeout: 20))
        enlarge.tap()
        XCTAssertTrue(app.buttons["Schließen"].waitForExistence(timeout: 5))
        let chart = app.descendants(matching: .any).matching(identifier: "chart-interaction").allElementsBoundByIndex.filter { $0.isHittable && $0.frame.height > 300 }
        shot(app, "t-diagramm-gross")
        XCTAssertFalse(chart.isEmpty, "Im Vollbild ist das Diagramm da")
        app.buttons["Schließen"].tap()
    }

    func testFigureZoomsAndResets() {
        let app = open("figur")
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20))
        sleep(3)
        web.pinch(withScale: 2.5, velocity: 2.5)
        let all = app.buttons["Ganz zeigen"]
        XCTAssertTrue(all.waitForExistence(timeout: 4), "Aufziehen vergrößert die Figur")
        web.swipeUp()
        sleep(1)
        shot(app, "t-figur-zoom")
        all.tap()
        XCTAssertTrue(all.waitForNonExistence(timeout: 4), "Ganz zeigen setzt zurück")
        sleep(1)
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        sleep(2)
        shot(app, "t-figur-tipp")
    }

    /// Nach dem Antippen ist die Figur vergrößert. Die Seite muss sich trotzdem scrollen lassen, auch über der Figur.
    func testZoomedFigureNeverBlocksScrolling() {
        let app = open("figur")
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20))
        sleep(3)
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertTrue(app.buttons["Ganz zeigen"].waitForExistence(timeout: 4))
        for round in 0..<3 {
            let before = web.frame.minY
            web.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).press(forDuration: 0.03, thenDragTo: web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
            sleep(1)
            XCTAssertLessThan(web.frame.minY, before - 60, "Runde \(round): nach unten scrollen")
            if round == 0 { shot(app, "t-figur-scroll") }
            app.swipeDown()
            app.swipeDown()
            sleep(1)
        }
        // Zwei Finger bewegen nur die Figur, danach geht Scrollen weiter.
        let rest = web.frame.minY
        web.pinch(withScale: 1.8, velocity: 2)
        XCTAssertEqual(web.frame.minY, rest, accuracy: 25)
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.75)).press(forDuration: 0.03, thenDragTo: web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        sleep(1)
        XCTAssertLessThan(web.frame.minY, rest - 60, "nach dem Aufziehen scrollen")
    }

    func testHomeScrollsAcrossTheFigure() {
        let app = open("heute")
        let web = app.webViews.firstMatch
        XCTAssertTrue(web.waitForExistence(timeout: 20))
        sleep(2)
        let title = app.staticTexts["Auf einen Blick"]
        for _ in 0..<4 where !(title.exists && title.isHittable) {
            let from = web.exists && web.frame.minY < 700 && web.frame.maxY > 300 ? web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)) : app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            from.press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)))
        }
        shot(app, "t-start-gewischt")
        XCTAssertTrue(title.exists && title.isHittable, "Über der Figur lässt sich die Seite scrollen")
    }

    func testWeekPlanSwapAndShoppingList() {
        let app = open("essensplan", parent: true)
        XCTAssertTrue(app.staticTexts["Diese Woche"].waitForExistence(timeout: 20))
        app.buttons["Einkaufsliste"].tap()
        XCTAssertTrue(app.buttons["Fertig"].waitForExistence(timeout: 4))
        shot(app, "t-einkauf")
        app.buttons["Fertig"].tap()
        let swap = app.buttons["Tauschen"].firstMatch
        for _ in 0..<8 where !(swap.exists && swap.isHittable) { app.swipeUp() }
        swap.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Statt ")).firstMatch.waitForExistence(timeout: 4))
        shot(app, "t-tauschen")
    }
}
