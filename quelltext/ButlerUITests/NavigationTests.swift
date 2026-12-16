import XCTest

final class NavigationTests: XCTestCase {
    @MainActor
    func testMenueUndVerbindung() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 45))

        func tippen(_ feld: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertTrue(feld.waitForExistence(timeout: 45), file: file, line: line)
            XCTAssertTrue(feld.wait(for: \.isHittable, toEqual: true, timeout: 30), file: file, line: line)
            feld.tap()
        }

        let menue = app.buttons["Menü öffnen"]
        let schliessen = app.buttons["Menü schließen"]
        tippen(menue)
        tippen(schliessen)
        XCTAssertTrue(schliessen.waitForNonExistence(timeout: 30))
        tippen(menue)
        XCTAssertTrue(schliessen.waitForExistence(timeout: 30))
        let einstellungen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Einstellungen")).firstMatch
        XCTAssertTrue(einstellungen.waitForExistence(timeout: 30))
        if !einstellungen.isHittable { app.swipeUp() }
        tippen(einstellungen)
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 30))
        let verbindung = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Nova zu Hause")).firstMatch
        tippen(verbindung)
        XCTAssertTrue(app.navigationBars["Verbindung"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Bild scannen"].waitForExistence(timeout: 30))
        // Keine Kamera öffnen und keine Erlaubnis anfordern.
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
