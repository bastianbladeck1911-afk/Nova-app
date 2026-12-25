#if targetEnvironment(simulator)
import XCTest

final class KompassEinwurfTests: XCTestCase {
    @MainActor
    func testKompassDirektSpeichernUndProjektPruefen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-kompasseinwurf", "-Nova.Ablauf.Morgen", "NO",
                               "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        let eingabe = element("kompass-eingabe")
        XCTAssertTrue(eingabe.waitForExistence(timeout: 45))
        XCTAssertTrue(eingabe.wait(for: \.isHittable, toEqual: true, timeout: 20))
        XCTAssertGreaterThan(eingabe.frame.midY, app.windows.firstMatch.frame.midY)
        eingabe.tap()
        let speichern = element("kompass-speichern")
        XCTAssertTrue(speichern.waitForExistence(timeout: 15))
        XCTAssertFalse(speichern.isEnabled)
        let text = "Molton bestellen"
        eingabe.typeText(text)
        let voll = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ==[c] %@", text), object: eingabe)
        XCTAssertEqual(XCTWaiter.wait(for: [voll], timeout: 20), .completed)
        XCTAssertTrue(speichern.wait(for: \.isEnabled, toEqual: true, timeout: 15))
        speichern.tap()
        let bestaetigung = element("einwurf-gesichert")
        XCTAssertTrue(bestaetigung.waitForExistence(timeout: 15))
        XCTAssertTrue(bestaetigung.label.contains("Jugendclub"))
        XCTAssertFalse(element("aufgabe-titel").exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
