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
        let eingabe = element("kompass-eingabe")
        XCTAssertTrue(eingabe.waitForExistence(timeout: 45), "Phase eingabe")
        XCTAssertTrue(eingabe.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase eingabe")
        eingabe.tap()
        eingabe.typeText("Molton bestellen")
        let sichern = element("kompass-speichern")
        XCTAssertTrue(sichern.wait(for: \.isEnabled, toEqual: true, timeout: 15))
        XCTAssertTrue(sichern.waitForExistence(timeout: 45), "Phase sichern")
        XCTAssertTrue(sichern.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase sichern")
        sichern.tap()
        XCTAssertTrue(element("einwurf-gesichert").waitForExistence(timeout: 15))
        let start = element("start-eingang")
        XCTAssertTrue(start.waitForExistence(timeout: 45), "Phase start")
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase start")
        start.tap()
        XCTAssertTrue(app.navigationBars["Eingang"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["Eingang gesperrt"].exists)
        let suche = element("eingang-suche")
        XCTAssertTrue(suche.waitForExistence(timeout: 45), "Phase suche")
        XCTAssertTrue(suche.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase suche")
        suche.tap()
        suche.typeText("Jugendclub molton")
        XCTAssertTrue(app.staticTexts["Auf diesem Gerät · 1 Treffer"].waitForExistence(timeout: 20))
        let loeschen = app.buttons["Suche löschen"]
        XCTAssertTrue(loeschen.waitForExistence(timeout: 45), "Phase loeschen")
        XCTAssertTrue(loeschen.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase loeschen")
        loeschen.tap()
        let verbinden = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gemeinsamen Eingang verbinden")).firstMatch
        XCTAssertTrue(verbinden.waitForExistence(timeout: 45), "Phase verbinden")
        XCTAssertTrue(verbinden.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase verbinden")
        verbinden.tap()
        XCTAssertTrue(app.navigationBars["Gemeinsamer Eingang"].waitForExistence(timeout: 15))
        let abbrechen = app.buttons["Abbrechen"]
        XCTAssertTrue(abbrechen.waitForExistence(timeout: 45), "Phase abbrechen")
        XCTAssertTrue(abbrechen.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase abbrechen")
        abbrechen.tap()
        XCTAssertTrue(suche.waitForExistence(timeout: 15))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
