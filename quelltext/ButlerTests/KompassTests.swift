import XCTest
@testable import Butler

final class KompassTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1800000000)

    func testPauseNeustartUndAblauf() throws {
        var uhr = Fokuszeit(aufgabe: UUID())
        uhr.umschalten(start)
        uhr.umschalten(start.addingTimeInterval(31))
        let daten = try JSONEncoder().encode(uhr)
        var neu = try JSONDecoder().decode(Fokuszeit.self, from: daten)
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(900)),269)
        neu.umschalten(start.addingTimeInterval(900))
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1168)),1)
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1169)),0)
        neu.umschalten(start.addingTimeInterval(1170))
        XCTAssertEqual(neu.sekunden(start.addingTimeInterval(1170)),300)
    }

    func testAlteMappe() throws {
        let p = try JSONDecoder().decode(Tagesplan.self,from: Data(#"{"punkte":[]}"#.utf8))
        XCTAssertNil(p.uhr)
        XCTAssertNil(Tagesauswahl(p,jetzt: start).fokus)
    }

    func testFokusBleibtBeimAnlegenUndEndetMitAufgabe() throws {
        var p = Tagesplan()
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "A")))
        var a = try XCTUnwrap(p.zuletzt)
        p.uhr = Fokuszeit(aufgabe: a.id)
        p.uhr?.umschalten(start)
        XCTAssertTrue(p.merken(Tagesaufgabe(titel: "B")))
        XCTAssertEqual(p.fokus,a.id)
        a.abschliessen(am: start)
        XCTAssertTrue(p.merken(a))
        XCTAssertFalse(p.merken(a))
        XCTAssertNil(p.uhr)
        let heute = Tagesauswahl(p,jetzt: start)
        XCTAssertEqual(heute.anzahlHeute,1)
        XCTAssertEqual(heute.fokus?.titel,"B")
        let morgen = Tagesauswahl(p,jetzt: start.addingTimeInterval(86400))
        XCTAssertEqual(morgen.anzahlHeute,0)
        XCTAssertEqual(morgen.erledigt.count,1)
    }

    func testSerieUndFilter() throws {
        var a = Tagesaufgabe(titel: "Serie",faellig: start,wiederholung: .taeglich)
        a.abschliessen(am: start)
        let plan = Tagesplan(punkte: [a,Tagesaufgabe(titel: "Pause",pausiert: true)])
        let tag = Tagesauswahl(plan,jetzt: start)
        XCTAssertEqual(tag.anzahlHeute,1)
        XCTAssertTrue(tag.heute.isEmpty)
        XCTAssertEqual(tag.spaeter,[a])
        XCTAssertEqual(tag.erledigt,[a])
        XCTAssertEqual(Tagesauswahl(plan,jetzt: try XCTUnwrap(a.faellig)).heute,[a])
    }
}
