#if targetEnvironment(simulator)
import XCTest

final class EingangBedienungTests: XCTestCase {
    @MainActor
    func testGedankeOhneTerminImEingang() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Echte Ansichten, je Start eine temporäre Tagesmappe ohne Zugang zum Server.
        app.launchArguments = ["-startblatttest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()

        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func tippen(_ id: String) {
            let knopf = element(id)
            XCTAssertTrue(knopf.waitForExistence(timeout: 30), id)
            XCTAssertTrue(knopf.wait(for: \.isHittable, toEqual: true, timeout: 20), id)
            knopf.tap()
        }

        XCTAssertTrue(element("startblatt-zustand").waitForExistence(timeout: 45))
        tippen("startblatt-mein-tag")
        XCTAssertTrue(app.navigationBars["Mein Tag"].waitForExistence(timeout: 30))
        tippen("plan-neu")
        tippen("aufgabe-titel")
        // SwiftUI meldet mehrzeilige Eingabefelder je nach System als TextField oder TextView.
        app.typeText("Koffer packen")
        let speichern = element("aufgabe-speichern")
        XCTAssertTrue(speichern.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        tippen("aufgabe-speichern")
        XCTAssertTrue(speichern.waitForNonExistence(timeout: 20))

        let eingang = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ==[c] %@", "Eingang")).firstMatch
        let eintrag = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Koffer packen")).firstMatch
        if !eintrag.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(eingang.waitForExistence(timeout: 20))
        XCTAssertTrue(eintrag.waitForExistence(timeout: 20))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
