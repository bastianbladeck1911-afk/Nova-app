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
        let suche = app.textFields["eingang-suche"]
        XCTAssertTrue(suche.waitForExistence(timeout: 45), "Phase suche")
        let verbinden = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Gemeinsamen Eingang verbinden")).firstMatch
        XCTAssertTrue(verbinden.waitForExistence(timeout: 45), "Phase verbinden")
        XCTAssertTrue(verbinden.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase verbinden")
        verbinden.tap()
        XCTAssertTrue(app.navigationBars["Gemeinsamer Eingang"].waitForExistence(timeout: 15))
        let abbrechen = app.buttons["Abbrechen"]
        XCTAssertTrue(abbrechen.waitForExistence(timeout: 45), "Phase abbrechen")
        XCTAssertTrue(abbrechen.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase abbrechen")
        abbrechen.tap()
        XCTAssertTrue(app.navigationBars["Gemeinsamer Eingang"].waitForNonExistence(timeout: 20))
        XCTAssertTrue(suche.wait(for: \.isHittable, toEqual: true, timeout: 20))
        // Bei einer laufenden Transition liefert die Erreichbarkeit allein noch
        // keinen Tastaturfokus. Erst im ruhenden Feld antippen und auf die
        // Bildschirmtastatur des Simulators warten.
        let ende = Date().addingTimeInterval(15)
        var alt = suche.frame
        while Date() < ende {
            Thread.sleep(forTimeInterval: 0.4)
            let ort = suche.frame
            if !ort.isEmpty && ort == alt && suche.isHittable { break }
            alt = ort
        }
        suche.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.5)).tap()
        let tastatur = app.keyboards.firstMatch
        if !tastatur.waitForExistence(timeout: 8) { suche.tap() }
        XCTAssertTrue(tastatur.waitForExistence(timeout: 20))
        suche.typeText("Jugendclub molton")
        XCTAssertTrue(app.staticTexts["Auf diesem Gerät · 1 Treffer"].waitForExistence(timeout: 20))
        let loeschen = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Suche löschen")).firstMatch
        XCTAssertTrue(loeschen.waitForExistence(timeout: 45), "Phase loeschen")
        XCTAssertTrue(loeschen.wait(for: \.isHittable, toEqual: true, timeout: 20), "Phase loeschen")
        loeschen.tap()
        XCTAssertTrue(loeschen.waitForNonExistence(timeout: 15))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
