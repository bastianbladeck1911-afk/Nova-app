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
        func warteAuf(_ stand: String, bei taste: XCUIElement) {
            let passt = NSPredicate(format: "value == %@", stand)
            let erwartet = XCTNSPredicateExpectation(predicate: passt, object: taste)
            XCTAssertEqual(XCTWaiter.wait(for: [erwartet], timeout: 15), .completed)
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
        warteAuf("1 von 2 an", bei: wohnen)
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
        oben.buttons.firstMatch.tap()
        XCTAssertTrue(wohnen.wait(for: \.isHittable, toEqual: true, timeout: 10))
        warteAuf("1 von 2 an", bei: wohnen)
        wohnen.tap()
        warteAuf("Alle aus", bei: wohnen)
        wohnen.tap()
        warteAuf("Alle an", bei: wohnen)
        warteAuf("An", bei: kueche)
        warteAuf("Aus", bei: essen)
        warteAuf("Aus", bei: schlafen)
    }
}
