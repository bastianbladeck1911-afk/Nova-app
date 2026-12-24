import XCTest

final class OfflineNeustartTests: XCTestCase {
    @MainActor
    func testNeustart() {
        continueAfterFailure = false
        let app = XCUIApplication()
        func oeffnen(_ phase: String) {
            app.launchArguments = [phase, "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
            app.launch()
            let lokal = app.buttons["Lokale Aufgaben mit Face ID öffnen"]
            XCTAssertTrue(lokal.waitForExistence(timeout: 45))
            lokal.tap()
            // Nur synthetische In-Memory-Prüfung; keine reale Face ID oder Gerätefreigabe.
            let status = app.descendants(matching: .any).matching(identifier: "lokal-tag-zustand").firstMatch
            XCTAssertTrue(status.waitForExistence(timeout: 45))
            let lokalPlan = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Ohne Nova zu Hause geöffnet"), object: status)
            XCTAssertEqual(XCTWaiter.wait(for: [lokalPlan], timeout: 20), .completed)
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Offline-Planprobe")).firstMatch.waitForExistence(timeout: 20))
            let tag = app.descendants(matching: .any).matching(identifier: "lokal-mein-tag").firstMatch
            XCTAssertTrue(tag.waitForExistence(timeout: 20))
            XCTAssertTrue(tag.wait(for: \.isHittable, toEqual: true, timeout: 20))
            tag.tap()
            XCTAssertTrue(app.navigationBars["Mein Tag"].waitForExistence(timeout: 30))
            let zurueck = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(zurueck.waitForExistence(timeout: 20))
            zurueck.tap()
            XCTAssertTrue(status.waitForExistence(timeout: 30))
            let feld = app.textFields["Aufgabe ändern"]
            if !feld.isHittable { app.swipeUp() }
            XCTAssertTrue(feld.waitForExistence(timeout: 30))
        }
        let offen = app.buttons.matching(identifier: "Blumen gießen abhaken")
        let fertig = app.staticTexts.matching(identifier: "Erledigt · Auf dem iPhone gespeichert")
        let hinweis = app.staticTexts["Auf dem iPhone gespeichert. Abgleich ausstehend."]
        func pruefen() {
            XCTAssertTrue(fertig.firstMatch.waitForExistence(timeout: 15))
            XCTAssertEqual(fertig.count, 1)
            XCTAssertEqual(offen.count, 0)
            XCTAssertTrue(hinweis.waitForExistence(timeout: 10))
        }
        oeffnen("-erstprobe")
        XCTAssertEqual(offen.count, 1)
        XCTAssertEqual(fertig.count, 0)
        XCTAssertFalse(hinweis.exists)
        offen.firstMatch.tap()
        pruefen()
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        oeffnen("-folgeprobe")
        pruefen()
        let sperren = app.buttons["Sperren und zurück"]
        if !sperren.isHittable { app.swipeUp() }
        XCTAssertTrue(sperren.wait(for: \.isHittable, toEqual: true, timeout: 20))
        sperren.tap()
        XCTAssertTrue(app.buttons["Lokale Aufgaben mit Face ID öffnen"].waitForExistence(timeout: 45))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "lokal-tag-zustand").firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Offline-Planprobe")).firstMatch.exists)
        app.buttons["Lokale Aufgaben mit Face ID öffnen"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lokal-tag-zustand").firstMatch.waitForExistence(timeout: 45))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Offline-Planprobe")).firstMatch.waitForExistence(timeout: 20))
    }
}
