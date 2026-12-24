import XCTest

final class StartblattBedienungTests: XCTestCase {
    @MainActor
    func testStartblattHakenNachrueckenUndRueckgaengig() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-startblatttest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let status = app.descendants(matching: .any).matching(identifier: "startblatt-zustand").firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 45))
        let offline = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Mein Tag liegt auf diesem iPhone"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [offline], timeout: 30), .completed)

        func haken(_ titel: String) -> XCUIElement {
            app.buttons.matching(identifier: "Abhaken: " + titel).firstMatch
        }
        let a = haken("Testaufgabe A"), b = haken("Testaufgabe B")
        let c = haken("Testaufgabe C"), d = haken("Testaufgabe D")
        for zeile in [a,b,c] {
            XCTAssertTrue(zeile.waitForExistence(timeout: 30))
        }
        XCTAssertFalse(d.exists, "Höchstens drei offene Aufgaben gleichzeitig")
        XCTAssertTrue(a.wait(for: \.isHittable, toEqual: true, timeout: 20))
        a.tap()
        XCTAssertTrue(a.waitForNonExistence(timeout: 20))
        XCTAssertTrue(d.waitForExistence(timeout: 20), "Die vierte Aufgabe rückt nach")
        let rueck = app.buttons.matching(identifier: "Abhaken rückgängig").firstMatch
        XCTAssertTrue(rueck.waitForExistence(timeout: 20))
        XCTAssertTrue(rueck.wait(for: \.isHittable, toEqual: true, timeout: 20))
        rueck.tap()
        XCTAssertTrue(a.waitForExistence(timeout: 20))
        XCTAssertTrue(d.waitForNonExistence(timeout: 20))
        let meinTag = app.descendants(matching: .any).matching(identifier: "startblatt-mein-tag").firstMatch
        XCTAssertTrue(meinTag.waitForExistence(timeout: 20))
        XCTAssertTrue(meinTag.wait(for: \.isHittable, toEqual: true, timeout: 20))
        meinTag.tap()
        XCTAssertTrue(app.navigationBars["Mein Tag"].waitForExistence(timeout: 30))
    }
    @MainActor
    func testGanztageskarteMitAbgleichweg() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-morgenkartentest", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        let zustand = app.descendants(matching: .any).matching(identifier: "startblatt-zustand").firstMatch
        let weg = app.descendants(matching: .any).matching(identifier: "startblatt-abgleich").firstMatch
        let stunde = app.descendants(matching: .any).matching(identifier: "morgen-probe-stunde").firstMatch
        XCTAssertTrue(zustand.waitForExistence(timeout: 45))
        let problem = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "Aufgabenstand auf diesem iPhone ungeklärt"), object: zustand)
        XCTAssertEqual(XCTWaiter.wait(for: [problem], timeout: 30), .completed)
        XCTAssertTrue(weg.waitForExistence(timeout: 20))
        XCTAssertTrue(stunde.label.contains("6"))
        XCTAssertFalse(app.buttons["Auf dem iPhone vorlesen"].exists)
        XCTAssertFalse(app.buttons["Überblick aktualisieren"].exists)
        let uhr = app.buttons.matching(identifier: "morgen-probe-uhr").firstMatch
        XCTAssertTrue(uhr.wait(for: \.isHittable, toEqual: true, timeout: 20))
        uhr.tap()
        let abends = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "23"), object: stunde)
        XCTAssertEqual(XCTWaiter.wait(for: [abends], timeout: 20), .completed)
        XCTAssertTrue(zustand.exists)
        XCTAssertTrue(weg.exists)
        XCTAssertFalse(app.buttons["Auf dem iPhone vorlesen"].exists)
        XCTAssertFalse(app.buttons["Überblick aktualisieren"].exists)
        XCTAssertTrue(weg.wait(for: \.isHittable, toEqual: true, timeout: 20))
        weg.tap()
        XCTAssertTrue(app.navigationBars["Meine Aufgaben"].waitForExistence(timeout: 30))
    }

}
