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
        // Nur das tatsächlich bedienbare Element verwenden. Während des Wechsels
        // kann SwiftUI vorübergehend auch den Container mit derselben Kennung melden.
        func tippen(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
            let treffer = app.descendants(matching: .any).matching(identifier: id)
            let erstes = treffer.firstMatch
            XCTAssertTrue(erstes.waitForExistence(timeout: 30), id, file: file, line: line)
            if !erstes.wait(for: \.isHittable, toEqual: true, timeout: 5) {
                let fenster = app.windows.firstMatch.frame
                let ort = erstes.frame
                if !ort.isEmpty && ort.midY > fenster.maxY - 40 {
                    app.swipeUp(velocity: .slow)
                } else if !ort.isEmpty && ort.midY < fenster.minY + 60 {
                    app.swipeDown(velocity: .slow)
                }
            }
            let ziel = treffer.allElementsBoundByIndex.first(where: { $0.isHittable }) ?? erstes
            XCTAssertTrue(ziel.wait(for: \.isHittable, toEqual: true, timeout: 20), id, file: file, line: line)
            ziel.tap()
            return ziel
        }

        let zustand = element("startblatt-zustand")
        XCTAssertTrue(zustand.waitForExistence(timeout: 45))
        // Erst nach dem abgeschlossenen Offline-Abruf ist die Position des Links stabil.
        let offline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Mein Tag liegt auf diesem iPhone"), object: zustand)
        XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 30), .completed)
        _ = tippen("startblatt-mein-tag")
        XCTAssertTrue(app.navigationBars["Mein Tag"].waitForExistence(timeout: 30))
        _ = tippen("plan-neu")
        XCTAssertTrue(app.navigationBars["Festhalten"].waitForExistence(timeout: 30))
        let feld = tippen("aufgabe-titel")
        let text = "Koffer packen"
        feld.typeText(text)
        let geschrieben = NSPredicate(format: "value ==[c] %@", text)
        let vollstaendig = XCTNSPredicateExpectation(predicate: geschrieben, object: feld)
        XCTAssertEqual(XCTWaiter.wait(for: [vollstaendig], timeout: 20), .completed, "Eingabe nicht vollständig")
        let speichern = element("aufgabe-speichern")
        XCTAssertTrue(speichern.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        _ = tippen("aufgabe-speichern")
        XCTAssertTrue(speichern.waitForNonExistence(timeout: 20))

        let eingang = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ==[c] %@", "Eingang")).firstMatch
        let eintrag = element("plan-eingang-eintrag")
        XCTAssertTrue(app.navigationBars["Mein Tag"].waitForExistence(timeout: 20))
        if !eintrag.waitForExistence(timeout: 10) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(eingang.waitForExistence(timeout: 20))
        XCTAssertTrue(eintrag.waitForExistence(timeout: 20))
        XCTAssertEqual(eintrag.label.lowercased(), text.lowercased(), "Text im Eingang verändert")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
