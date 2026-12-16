import XCTest

final class NavigationTests: XCTestCase {
    @MainActor
    func testMenueUndVerbindung() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        defer { app.terminate() }
        func tippen(_ feld: XCUIElement) {
            XCTAssertTrue(feld.waitForExistence(timeout: 12))
            XCTAssertTrue(feld.isHittable)
            feld.tap()
        }
        let menue = app.buttons["Menü öffnen"]
        tippen(menue)
        tippen(app.buttons["Menü schließen"])
        tippen(menue)
        let einstellungen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Einstellungen")).firstMatch
        XCTAssertTrue(einstellungen.waitForExistence(timeout: 10))
        if !einstellungen.isHittable { app.swipeUp() }
        tippen(einstellungen)
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10))
        tippen(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Nova zu Hause")).firstMatch)
        XCTAssertTrue(app.navigationBars["Verbindung"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Bild scannen"].waitForExistence(timeout: 10))
        // Keine Kamera öffnen und keine Erlaubnis anfordern.
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
