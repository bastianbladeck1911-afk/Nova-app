import XCTest
@testable import Butler

final class AlltagTests: XCTestCase {
    private var kal: Calendar {
        var wert = Calendar(identifier: .gregorian)
        wert.timeZone = TimeZone(secondsFromGMT: 0)!
        return wert
    }

    private func tag(_ stunde: Int) -> Date {
        // Freitag in der ersten Januarwoche.
        Date(timeIntervalSince1970: Double(86400 + stunde * 3600))
    }

    func testNurLaufendeUndBaldigeTermine() throws {
        let liste = [
            Termin(id: "a", titel: "Vorbei", beginn: tag(6), ganztags: false, ende: tag(9)),
            Termin(id: "b", titel: "Laufend", beginn: tag(8), ganztags: false, ende: tag(11)),
            Termin(id: "c", titel: "Parallel", beginn: tag(8), ganztags: false, ende: tag(10)),
            Termin(id: "d", titel: "Bald", beginn: tag(10), ganztags: false)
        ]
        let s = try XCTUnwrap(Morgenblick.text(jetzt: tag(9), termine: liste, erinnerungen: [], kalender: kal))
        XCTAssertTrue(s.contains("Laufend") && s.contains("Bald") && s.contains("10:00"))
        XCTAssertFalse(s.contains("Vorbei"))
        XCTAssertEqual(s.filter { $0 == "." }.count, 3)
    }

    func testHeuteVorAltenAufgaben() throws {
        let liste = [Aufgabe(id: "a", titel: "Alt", faellig: tag(-2)),
                     Aufgabe(id: "b", titel: "Heute", faellig: tag(0)),
                     Aufgabe(id: "c", titel: "Einkauf", faellig: tag(12))]
        let s = try XCTUnwrap(Morgenblick.text(jetzt: tag(9), termine: nil, erinnerungen: liste, kalender: kal))
        XCTAssertTrue(s.contains("12:00") && s.contains("Einkauf") && s.contains("von früher"))
        XCTAssertFalse(s.contains("Alt"))
        XCTAssertEqual(s.filter { $0 == "." }.count, 1)
    }

    func testSpaeterVerschiebtNurDiesenTermin() {
        var a = Tagesaufgabe(titel: "Plan", faellig: tag(8), wiederholung: .taeglich)
        a.spaeter(jetzt: tag(9), kalender: kal)
        XCTAssertEqual(a.faellig, tag(9).addingTimeInterval(900))
        a.abschliessen(am: tag(10), kalender: kal)
        XCTAssertEqual(a.faellig, tag(32))
    }

    func testArbeitstageUndPause() {
        var a = Tagesaufgabe(titel: "Plan", faellig: tag(8), wiederholung: .werktags)
        a.naechsterTag(jetzt: tag(9), werktag: true, kalender: kal)
        XCTAssertEqual(a.faellig, tag(80))
        a.pausiert = true
        a.spaeter(jetzt: tag(9), kalender: kal)
        XCTAssertEqual(a.faellig, tag(80))
    }

    func testRueckgaengigSchontOffeneSortierung() throws {
        var p = Tagesplan()
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "Lesen")))
        let a = try XCTUnwrap(p.zuletzt)
        var fertig = a
        fertig.fertig = true
        XCTAssertTrue(p.merken(fertig))
        let schritt = LetzteAenderung(aufgabe: a, danach: p.punkte[0], fokus: a.id)
        p.pause = .eingang("Probe", jetzt: tag(10))
        let neu = try XCTUnwrap(schritt.zurueck(in: p))
        XCTAssertTrue(neu.punkte[0].aktiv)
        XCTAssertEqual(neu.pause, p.pause)
        XCTAssertNil(schritt.zurueck(in: neu))
    }
}
