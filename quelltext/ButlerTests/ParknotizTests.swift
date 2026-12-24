import XCTest
@testable import Butler

final class ParknotizTests: XCTestCase {
    func testAlteTagesmappeOhneParkplatzBleibtLesbar() throws {
        let vorher = Data(#"{"punkte":[]}"#.utf8)
        var plan = try JSONDecoder().decode(Tagesplan.self, from: vorher)
        XCTAssertNil(plan.parkplatz)
        let notiz = Parknotiz(schritt: "Brett gemessen.", frage: "Wo ist der Winkel?")
        plan.parkplatz = ["probe": notiz]
        let daten = try JSONEncoder().encode(plan)
        let neu = try JSONDecoder().decode(Tagesplan.self, from: daten)
        XCTAssertEqual(neu.parkplatz?["probe"], notiz)
        XCTAssertTrue(neu.punkte.isEmpty)
        XCTAssertNil(neu.pause)
    }

    func testBeideAngabenSindNoetig() {
        var notiz = Parknotiz()
        XCTAssertFalse(notiz.vollstaendig)
        notiz.frage = "Wie geht es weiter?"
        notiz.schritt = " \n"
        XCTAssertFalse(notiz.vollstaendig)
        notiz.schritt = "Brett gemessen."
        XCTAssertTrue(notiz.vollstaendig)
        notiz.frage = "\t"
        XCTAssertFalse(notiz.vollstaendig)
    }
}
