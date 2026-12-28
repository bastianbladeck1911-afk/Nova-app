#if targetEnvironment(simulator)
import XCTest

final class KompassAlltagTests: XCTestCase {
    private let app = XCUIApplication()

    @MainActor private func starten() {
        continueAfterFailure = false
        app.launchArguments = ["-kompasseinwurf", "-Nova.Ablauf.Morgen", "NO",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(element("kompass-eingabe").waitForExistence(timeout: 45))
    }

    @MainActor private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor private func tippen(_ id: String) {
        let ziel = element(id)
        XCTAssertTrue(ziel.wait(for: \.isHittable, toEqual: true, timeout: 20), id)
        ziel.tap()
    }

    @MainActor private func notieren(_ text: String) {
        let feld = element("kompass-eingabe")
        feld.typeText(text)
        let voll = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ==[c] %@", text), object: feld)
        XCTAssertEqual(XCTWaiter.wait(for: [voll], timeout: 20), .completed)
        tippen("kompass-speichern")
    }

    // Nur unter -kompasseinwurf, einer frischen synthetischen Mappe ohne echte Daten.
    @MainActor private func ansicht(_ name: String) {
        let anhang = XCTAttachment(screenshot: app.screenshot())
        anhang.name = "NovaMuster-" + name
        anhang.lifetime = .keepAlways
        add(anhang)
    }

    @MainActor func testVomLeerenTagZumLaufendenFokus() throws {
        starten()
        XCTAssertTrue(element("fokus-planen").waitForExistence(timeout: 20))
        ansicht("Start")
        tippen("kompass-eingabe")
        XCTAssertTrue(element("kompass-speichern").waitForExistence(timeout: 20))
        notieren("Blumen holen")
        XCTAssertTrue(element("einwurf-gesichert").waitForExistence(timeout: 15))
        tippen("fokus-direkt")
        XCTAssertTrue(element("fokus-uhr").waitForExistence(timeout: 20))
        ansicht("Fokus")
        tippen("fokus-uhr")
        XCTAssertTrue(element("kleiner-schritt").waitForExistence(timeout: 20))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor func testMitschriftNimmtZweiPunkteOhneErneutesAntippenAn() throws {
        starten()
        tippen("kompass-sitzung")
        tippen("kompass-eingabe")
        XCTAssertTrue(element("kompass-speichern").waitForExistence(timeout: 20))
        notieren("Plakate drucken")
        XCTAssertTrue(element("sitzung-punkt-1").waitForExistence(timeout: 15))
        notieren("Raum reservieren")
        XCTAssertTrue(element("sitzung-punkt-2").waitForExistence(timeout: 15))
        tippen("einwurf-tastatur")
        XCTAssertTrue(element("sitzung-projekt").waitForExistence(timeout: 15))
        ansicht("Sitzung")
        tippen("kompass-jetzt")
        tippen("start-eingang")
        XCTAssertTrue(element("eingang-suche").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Abhaken in Mein Tag · Plakate drucken"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Abhaken in Mein Tag · Raum reservieren"].waitForExistence(timeout: 15))
        ansicht("Eingang")
    }
}
#endif
