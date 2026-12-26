#if targetEnvironment(simulator)
import XCTest

final class KompassSuchenTests: XCTestCase {
    @MainActor
    func testEinwurfUeberEingangUndProjektWiederfinden() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-kompasseinwurf", "-Nova.Ablauf.Morgen", "NO",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func druecken(_ ziel: XCUIElement, _ zeile: UInt = #line) {
            XCTAssertTrue(ziel.waitForExistence(timeout: 45), line: zeile)
            XCTAssertTrue(ziel.wait(for: \.isHittable, toEqual: true, timeout: 20), line: zeile)
            ziel.tap()
        }
        let eingabe = element("kompass-eingabe")
        druecken(eingabe)
        eingabe.typeText("Molton bestellen")
        let sichern = element("kompass-speichern")
        XCTAssertTrue(sichern.wait(for: \.isEnabled, toEqual: true, timeout: 15))
        druecken(sichern)
        XCTAssertTrue(element("einwurf-gesichert").waitForExistence(timeout: 15))
        druecken(element("start-eingang"))
        let suche = element("eingang-suche")
        druecken(suche)
        suche.typeText("Jugendclub molton")
        XCTAssertTrue(app.staticTexts["Auf diesem Gerät · 1 Treffer"].waitForExistence(timeout: 20))
        druecken(app.buttons["Suche löschen"])
        druecken(app.buttons["Gemeinsamen Eingang verbinden"])
        XCTAssertTrue(app.navigationBars["Gemeinsamer Eingang"].waitForExistence(timeout: 15))
        druecken(app.buttons["Abbrechen"])
        XCTAssertTrue(suche.waitForExistence(timeout: 15))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
