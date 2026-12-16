import XCTest

final class NavigationTests: XCTestCase {
    @MainActor
    func testMenueUndVerbindung() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 45))

        // Die Beschriftungen sind für Menschen. Stabile Bedienelemente unabhängig
        // von der Zusammenfassung durch VoiceOver und den Zeilenumbrüchen suchen.
        func element(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: name).firstMatch
        }

        let oeffnen = element("menue-oeffnen")
        let schliessen = element("menue-schliessen")
        XCTAssertTrue(oeffnen.waitForExistence(timeout: 45))
        XCTAssertTrue(oeffnen.wait(for: \.isHittable, toEqual: true, timeout: 30))
        oeffnen.tap()
        XCTAssertTrue(schliessen.waitForExistence(timeout: 30))
        XCTAssertTrue(schliessen.wait(for: \.isHittable, toEqual: true, timeout: 30))
        schliessen.tap()
        XCTAssertTrue(schliessen.waitForNonExistence(timeout: 30))
        XCTAssertTrue(oeffnen.wait(for: \.isHittable, toEqual: true, timeout: 30))
        oeffnen.tap()
        XCTAssertTrue(schliessen.waitForExistence(timeout: 30))

        let einstellungen = element("menue-einstellungen")
        XCTAssertTrue(einstellungen.waitForExistence(timeout: 30))
        XCTAssertTrue(einstellungen.wait(for: \.isHittable, toEqual: true, timeout: 30))
        einstellungen.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 30))
        let verbindung = element("verbindung-anzeigen")
        XCTAssertTrue(verbindung.waitForExistence(timeout: 30))
        XCTAssertTrue(verbindung.wait(for: \.isHittable, toEqual: true, timeout: 30))
        verbindung.tap()
        XCTAssertTrue(app.navigationBars["Verbindung"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Bild scannen"].waitForExistence(timeout: 30))
        // Keine Kamera öffnen und keine Erlaubnis anfordern.
        XCTAssertFalse(app.alerts.firstMatch.exists)
        // Den laufenden Simulator räumt der Testrechner auf. Ein zusätzliches
        // terminate() kann beim Abbau der Bedienungssitzung ins Zeitlimit laufen.
        XCTAssertEqual(app.state, .runningForeground)
    }
}
