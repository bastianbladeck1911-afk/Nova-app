import XCTest
@testable import Butler

final class MorgenblickTests: XCTestCase {
    private var kal: Calendar {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(secondsFromGMT: 0)!
        return k
    }
    private func zeit(_ stunde: Int, _ minute: Int = 0) -> Date {
        Date(timeIntervalSince1970: Double(86400 + stunde * 3600 + minute * 60))
    }
    func testZeitfensterUndLeereErlaubnis() {
        XCTAssertFalse(Morgenblick.offen(zeit(7, 59), kal))
        XCTAssertTrue(Morgenblick.offen(zeit(8), kal))
        XCTAssertTrue(Morgenblick.offen(zeit(21, 59), kal))
        XCTAssertFalse(Morgenblick.offen(zeit(22), kal))
        XCTAssertNil(Morgenblick.text(jetzt: zeit(8), termine: nil, erinnerungen: nil, kalender: kal))
        XCTAssertNil(Morgenblick.text(jetzt: zeit(7), termine: [], erinnerungen: [], kalender: kal))
    }
    func testAuswahlReihenfolgeUndDreiSaetze() throws {
        let reich = [Termin(id: "a", titel: "Einkauf. Neu?!", beginn: zeit(9), ganztags: false),
                     Termin(id: "b", titel: "Lesen", beginn: zeit(14), ganztags: false),
                     Termin(id: "c", titel: "Morgen", beginn: zeit(24), ganztags: false)]
        let auf = [Aufgabe(id: "a", titel: "Paket", faellig: zeit(0).addingTimeInterval(-90)),
                   Aufgabe(id: "b", titel: "Später", faellig: zeit(25))]
        let t = try XCTUnwrap(Morgenblick.text(jetzt: zeit(8), termine: reich, erinnerungen: auf, kalender: kal))
        XCTAssertEqual(t.filter { $0 == "." }.count, 3)
        XCTAssertTrue(t.contains("09:00") && t.contains("Paket") && t.contains("überfällig"))
        XCTAssertFalse(t.contains("Morgen") || t.contains("Später") || t.contains("!"))
    }
    func testNurEineErlaubnis() throws {
        let t = try XCTUnwrap(Morgenblick.text(jetzt: zeit(8), termine: nil, erinnerungen: [], kalender: kal))
        XCTAssertFalse(t.contains("Termin"))
    }
}