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
            XCTAssertTrue(app.textFields["Aufgabe ändern"].waitForExistence(timeout: 90))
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
    }
}
