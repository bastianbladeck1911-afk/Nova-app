import XCTest
@testable import Butler

final class TageshinweiseTests: XCTestCase {
    private var kalender: Calendar {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(secondsFromGMT: 0)!
        return k
    }

    private func zeit(_ stunde: Int, _ minute: Int = 0) -> Date {
        Date(timeIntervalSince1970: Double(86400 + stunde * 3600 + minute * 60))
    }

    func testTageshinweiseNurAktivUndMitTermin() {
        var plan = Tagesplan(punkte: [
            Tagesaufgabe(titel: "A", faellig: zeit(9)),
            Tagesaufgabe(titel: "B", faellig: zeit(12), pausiert: true),
            Tagesaufgabe(titel: "C", faellig: zeit(13), fertig: true),
            Tagesaufgabe(titel: "D", faellig: zeit(14), abgelegt: true),
            Tagesaufgabe(titel: "E"),
            Tagesaufgabe(titel: "F", faellig: zeit(8))
        ])
        let fenster = Hinweisfenster()
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(8), kalender: kalender), [zeit(9)])
        plan.punkte[0].abschliessen(am: zeit(8, 15), kalender: kalender)
        XCTAssertTrue(fenster.zeiten(plan, jetzt: zeit(8, 15), kalender: kalender).isEmpty)
    }

    func testTageshinweiseRuhezeitBuendeltOhneFristAenderung() {
        let plan = Tagesplan(punkte: [
            Tagesaufgabe(titel: "A", faellig: zeit(6)),
            Tagesaufgabe(titel: "B", faellig: zeit(8)),
            Tagesaufgabe(titel: "C", faellig: zeit(8, 1)),
            Tagesaufgabe(titel: "D", faellig: zeit(21)),
            Tagesaufgabe(titel: "E", faellig: zeit(23))
        ])
        let fenster = Hinweisfenster()
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(1), kalender: kalender), [zeit(8), zeit(32)])
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(23), kalender: kalender), [zeit(32)])
        XCTAssertEqual(plan.punkte.last?.faellig, zeit(23))
    }

    func testTageshinweiseSnoozeUndFristBleibenGetrennt() {
        let plan = Tagesplan(punkte: [
            Tagesaufgabe(titel: "A", faellig: zeit(11), ruheBis: zeit(10)),
            Tagesaufgabe(titel: "B", ruheBis: zeit(12)),
            Tagesaufgabe(titel: "C", faellig: zeit(8), ruheBis: zeit(13))
        ])
        let fenster = Hinweisfenster()
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(9), kalender: kalender),
                       [zeit(10), zeit(11), zeit(12), zeit(13)])
    }

    func testTageshinweiseFokusPauseUndNaechsterMorgen() {
        let aufgabe = Tagesaufgabe(titel: "A", faellig: zeit(19, 10))
        let uhr = Fokuszeit(aufgabe: aufgabe.id, minuten: 15, ende: zeit(19, 15))
        let plan = Tagesplan(punkte: [aufgabe], uhr: uhr)
        var fenster = Hinweisfenster()
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(19), kalender: kalender), [zeit(19, 15)])
        fenster.pauseSeit = zeit(19)
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(19), kalender: kalender), [zeit(32)])
        XCTAssertEqual(fenster.zeiten(plan, jetzt: zeit(29), kalender: kalender), [zeit(32)])
        XCTAssertTrue(fenster.zeiten(plan, jetzt: zeit(32), kalender: kalender).isEmpty)
    }

    func testTageshinweiseStrikteRuhegrenzen() {
        let plan = Tagesplan(punkte: [
            Tagesaufgabe(titel: "A", faellig: zeit(8).addingTimeInterval(-0.2)),
            Tagesaufgabe(titel: "B", faellig: zeit(21).addingTimeInterval(-0.5)),
            Tagesaufgabe(titel: "C", faellig: zeit(21).addingTimeInterval(-1))
        ])
        XCTAssertEqual(Hinweisfenster().zeiten(plan, jetzt: zeit(7), kalender: kalender),
                       [zeit(8), zeit(21).addingTimeInterval(-1), zeit(32)])
    }

    func testTageshinweiseZeitumstellung() throws {
        var berlin = kalender
        berlin.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let datum = try XCTUnwrap(berlin.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 22)))
        let morgen = try XCTUnwrap(berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 8)))
        let plan = Tagesplan(punkte: [Tagesaufgabe(titel: "A", faellig: datum)])
        XCTAssertEqual(Hinweisfenster().zeiten(plan, jetzt: datum, kalender: berlin), [morgen])
    }

    func testTageshinweiseGrenzeUndReihenfolge() {
        var plan = Tagesplan()
        for i in (0..<40).reversed() {
            plan.punkte.append(Tagesaufgabe(titel: String(i), faellig: zeit(9, i * 10)))
        }
        let zeiten = Hinweisfenster().zeiten(plan, jetzt: zeit(7), kalender: kalender)
        XCTAssertEqual(zeiten.count, 32)
        XCTAssertEqual(zeiten.first, zeit(9))
        XCTAssertEqual(zeiten.last, zeit(14, 10))
    }
}
