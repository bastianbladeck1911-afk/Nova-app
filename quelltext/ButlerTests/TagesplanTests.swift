import XCTest
@testable import Butler

final class TagesplanTests: XCTestCase {
    private var k: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }
    private func tag(_ m: Int, _ d: Int) -> Date {
        k.date(from: DateComponents(year: 2027, month: m, day: d, hour: 10))!
    }
    func testMonatsendeUndSprungUeberAusfall() {
        var a = Tagesaufgabe(titel: "Plan", faellig: tag(1,31), wiederholung: .monat)
        a.abschliessen(am: tag(1,31), kalender: k)
        XCTAssertEqual(a.faellig, tag(2,28))
        a.abschliessen(am: tag(2,28), kalender: k)
        XCTAssertEqual(a.faellig, tag(3,31))
        a.abschliessen(am: tag(6,5), kalender: k)
        XCTAssertEqual(a.faellig, tag(6,30))
    }
    func testWochentageUndSommerzeit() {
        XCTAssertEqual(Wiederholung.werktags.weiter(ab: tag(3,26), nach: tag(3,26), kalender: k), tag(3,29))
        XCTAssertEqual(Wiederholung.woche.weiter(ab: tag(3,25), nach: tag(3,25), kalender: k), tag(4,1))
        XCTAssertEqual(Wiederholung.taeglich.weiter(ab: tag(3,27), nach: tag(3,27), kalender: k), tag(3,28))
    }
    func testWiedereinstiegUndDoppelklick() throws {
        var p = Tagesplan()
        let a = Tagesaufgabe(titel: "Termin buchen", quelle: "probe")
        XCTAssertTrue(p.merken(a))
        XCTAssertFalse(p.merken(a))
        XCTAssertFalse(p.merken(Tagesaufgabe(titel: "Kopie", quelle: "probe")))
        var b = try XCTUnwrap(p.zuletzt)
        XCTAssertTrue(b.winzig.contains("Zeitpunkt"))
        b.pausiert = true
        b.abschliessen(am: Date())
        XCTAssertFalse(b.fertig)
        XCTAssertTrue(p.merken(b))
        XCTAssertNil(p.zuletzt)
        XCTAssertEqual(try JSONDecoder().decode(Tagesplan.self, from: JSONEncoder().encode(p)), p)
    }
    func testArchivBleibtWiederherstellbar() throws {
        var plan = Tagesplan()
        XCTAssertTrue(plan.merken(Tagesaufgabe(titel: "Probe")))
        var punkt = try XCTUnwrap(plan.zuletzt)
        punkt.abgelegt = true
        XCTAssertTrue(plan.merken(punkt))
        XCTAssertNil(plan.zuletzt)
        var zurueck = try XCTUnwrap(plan.punkte.first)
        zurueck.abgelegt = false
        XCTAssertTrue(plan.merken(zurueck))
        XCTAssertEqual(plan.zuletzt?.titel, "Probe")
    }

    func testAendernSchiebenErledigen() throws {
        var p = Tagesplan()
        XCTAssertFalse(p.merken(Tagesaufgabe()))
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "Probe")))
        var a = try XCTUnwrap(p.zuletzt)
        a.titel = "Anders"
        a.verschieben(auf: tag(1,15))
        XCTAssertTrue(p.merken(a))
        XCTAssertEqual(p.zuletzt?.faellig, tag(1,15))
        var b = try XCTUnwrap(p.zuletzt)
        b.abschliessen(am: tag(1,15))
        XCTAssertTrue(p.merken(b))
        XCTAssertNil(p.zuletzt)
        XCTAssertEqual(p.punkte.count, 1)
    }
}