import XCTest

final class KartenBedienungTests: XCTestCase {
    @MainActor
    func testKartenUndGedankenHabenEigenenPlatz() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-kartentest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        func element(_ name: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: name).firstMatch
        }
        let nein = element("kartennein")
        let ordnen = element("gedanken-ordnen")
        let hinweis = element("gedanken-hinweis")
        let frage = element("kartenfrage")
        for e in [nein, ordnen, hinweis, frage] {
            XCTAssertTrue(e.waitForExistence(timeout: 45))
        }
        XCTAssertTrue(nein.wait(for: \.isHittable, toEqual: true, timeout: 30))
        XCTAssertTrue(ordnen.wait(for: \.isHittable, toEqual: true, timeout: 30))
        XCTAssertLessThanOrEqual(nein.frame.maxY, ordnen.frame.minY)
        XCTAssertLessThanOrEqual(frage.frame.maxY, ordnen.frame.minY)
        XCTAssertLessThanOrEqual(ordnen.frame.maxY, hinweis.frame.minY + 1)
        XCTAssertTrue(frage.isHittable)
        frage.swipeLeft()
        let weg = element("karten-zurueck")
        XCTAssertTrue(weg.waitForExistence(timeout: 25))
        XCTAssertTrue(nein.waitForNonExistence(timeout: 15))
        weg.tap()
        XCTAssertTrue(nein.waitForExistence(timeout: 20))
        XCTAssertTrue(nein.wait(for: \.isHittable, toEqual: true, timeout: 20))
        nein.tap()
        XCTAssertTrue(nein.waitForNonExistence(timeout: 25))
        XCTAssertFalse(weg.exists)
        XCTAssertTrue(ordnen.isHittable)
        XCTAssertTrue(hinweis.exists)
    }
}
