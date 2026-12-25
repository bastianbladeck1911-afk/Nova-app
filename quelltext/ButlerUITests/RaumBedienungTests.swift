import XCTest

final class RaumBedienungTests: XCTestCase {
    @MainActor
    func testTippenSchaltetUndHaltenOeffnetNurDenRaum() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-raumtest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        func element(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: name).firstMatch
        }
        // Nach Navigation und bestätigter Änderung kann die bisherige Kachel ersetzt
        // worden sein. Identität und exakten Zustand in derselben Momentaufnahme prüfen.
        func warteAuf(_ stand: String, bei id: String, datei: StaticString = #filePath, zeile: UInt = #line) {
            let passt = NSPredicate(format: "identifier == %@ AND value == %@", id, stand)
            let aktuell = app.descendants(matching: .any).matching(passt).firstMatch
            XCTAssertTrue(aktuell.waitForExistence(timeout: 15),
                          "Bestätigter Zustand der simulierten Raumtaste fehlt", file: datei, line: zeile)
        }
        let wohnen = element("raum-Wohnzimmer")
        let essen = element("raum-Esszimmer")
        let kueche = element("raum-Küche")
        let schlafen = element("raum-Schlafzimmer")
        for taste in [wohnen, essen, kueche, schlafen] {
            XCTAssertTrue(taste.waitForExistence(timeout: 45))
            XCTAssertTrue(taste.wait(for: \.isHittable, toEqual: true, timeout: 20))
        }
        XCTAssertLessThanOrEqual(wohnen.frame.maxX, essen.frame.minX)
        XCTAssertLessThanOrEqual(essen.frame.maxY, schlafen.frame.minY)
        XCTAssertLessThanOrEqual(kueche.frame.maxX, schlafen.frame.minX)
        warteAuf("1 von 2 an", bei: "raum-Wohnzimmer")
        wohnen.press(forDuration: 0.9)
        let oben = app.navigationBars["Wohnzimmer"]
        XCTAssertTrue(oben.waitForExistence(timeout: 15))
        let an = element("raum-alle-an")
        let aus = element("raum-alle-aus")
        XCTAssertTrue(an.waitForExistence(timeout: 10))
        // Im gemischten Raum müssen nach dem langen Druck beide Aktionen möglich bleiben.
        XCTAssertTrue(an.isEnabled)
        XCTAssertTrue(aus.isEnabled)
        let dimmer = app.buttons["Helligkeit von Fenster"]
        XCTAssertTrue(dimmer.waitForExistence(timeout: 10))
        dimmer.tap()
        XCTAssertTrue(app.sliders["Helligkeit"].waitForExistence(timeout: 10))
        app.buttons["Fertig"].tap()
        XCTAssertTrue(app.sliders["Helligkeit"].waitForNonExistence(timeout: 15))
        let zurueck = oben.buttons.firstMatch
        XCTAssertTrue(zurueck.wait(for: \.isHittable, toEqual: true, timeout: 15))
        zurueck.tap()
        XCTAssertTrue(oben.waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.navigationBars["Haussteuerung"].waitForExistence(timeout: 15))

        // Eine zurückgleitende Kachel kann bereits existieren, während ihre
        // Bildschirmposition noch wechselt. Erst am ruhenden Ziel einmal tippen.
        func raumEinmalTippen() {
            let taste = element("raum-Wohnzimmer")
            XCTAssertTrue(taste.wait(for: \.isHittable, toEqual: true, timeout: 15))
            let ende = Date().addingTimeInterval(15)
            var vorher = taste.frame
            while Date() < ende {
                // Im separaten UI-Testprozess messen. Die App bleibt frei für ihre Animation.
                Thread.sleep(forTimeInterval: 0.3)
                let rahmen = taste.frame
                if !rahmen.isEmpty && vorher == rahmen && taste.isHittable {
                    taste.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    return
                }
                vorher = rahmen
            }
            XCTFail("Raumtaste blieb während der Rückkehr in Bewegung")
        }
        warteAuf("1 von 2 an", bei: "raum-Wohnzimmer")
        raumEinmalTippen()
        warteAuf("Alle aus", bei: "raum-Wohnzimmer")
        raumEinmalTippen()
        warteAuf("Alle an", bei: "raum-Wohnzimmer")
        warteAuf("An", bei: "raum-Küche")
        warteAuf("Aus", bei: "raum-Esszimmer")
        warteAuf("Aus", bei: "raum-Schlafzimmer")
    }
}
