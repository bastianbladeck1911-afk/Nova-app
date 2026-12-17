import XCTest
@testable import Butler

final class WeiterTests: XCTestCase {
    let jetzt = Date(timeIntervalSince1970: 3600)

    func testWiederanlaufMitDerselbenNummer() throws {
        var p = Sortierpause.eingang("Garten", jetzt: jetzt)
        XCTAssertTrue(p.starten(jetzt))
        var erneut = try JSONDecoder().decode(Sortierpause.self, from: JSONEncoder().encode(p))
        erneut.nachNeustart()
        XCTAssertTrue(erneut.starten(jetzt))
        XCTAssertEqual(p.id, erneut.id)
        XCTAssertFalse(erneut.starten(jetzt))
        erneut.ergebnis(nil, jetzt: jetzt)
        XCTAssertFalse(erneut.starten(jetzt))
        XCTAssertTrue(erneut.starten(erneut.ab))
        XCTAssertEqual(p.id, erneut.id)
    }

    func testServerWartetUndAntwortKommt() {
        var p = Sortierpause.eingang("Probe", jetzt: jetzt)
        XCTAssertTrue(p.starten(jetzt))
        p.ergebnis(Gedankenantwort(pause: true, zustand: "wartet", ab: 5400,
                                   punkte: [], frage: "", hinweis: "Pause"), jetzt: jetzt)
        XCTAssertTrue(p.serverWartet == true)
        XCTAssertFalse(p.starten(jetzt))
        XCTAssertTrue(p.starten(Date(timeIntervalSince1970: 5400)))
        p.ergebnis(Gedankenantwort(zustand: "fertig", punkte: [], frage: "Wann?", hinweis: ""), jetzt: jetzt)
        XCTAssertEqual(p.frage, "Wann?")
        XCTAssertFalse(p.starten(.distantFuture))
    }

    func testUnklarerAbschlussBleibtGesperrt() {
        var p = Sortierpause.eingang("Probe", jetzt: jetzt)
        XCTAssertTrue(p.starten(jetzt))
        p.ergebnis(Gedankenantwort(zustand: "unklar", punkte: [], frage: "", hinweis: "Prüfen"), jetzt: jetzt)
        p.nachNeustart()
        XCTAssertFalse(p.starten(.distantFuture))
        XCTAssertEqual(p.meldung, "Prüfen")
    }

    func testAltstandKannKeinenZweitenVersuchAusloesen() {
        var alt = Sortierpause(text: "Probe", jetzt: jetzt)
        XCTAssertTrue(alt.starten(alt.ab))
        alt.nachNeustart()
        XCTAssertFalse(alt.starten(.distantFuture))
    }
    func testNurNeuePruefungBehaeltVorherigeSicherung() {
        var p = Sortierpause.eingang("Probe", jetzt: jetzt)
        XCTAssertTrue(p.starten(jetzt))
        let erster = Tagesplan(pause: p)
        p.ergebnis(nil, jetzt: jetzt)
        var naechster = Tagesplan(pause: p)
        XCTAssertTrue(erster.nurPruefung(gegen: naechster))
        naechster.punkte.append(Tagesaufgabe(titel: "Lesen"))
        XCTAssertFalse(erster.nurPruefung(gegen: naechster))
        XCTAssertFalse(Tagesplan().nurPruefung(gegen: erster))
        XCTAssertFalse(erster.nurPruefung(gegen: Tagesplan()))
    }

    func testKostenOhneRundungAufNull() {
        XCTAssertEqual(Sprachkosten.dollar(0), "0,00 USD")
        XCTAssertEqual(Sprachkosten.dollar(3), "0,000003 USD")
        XCTAssertEqual(Sprachkosten.dollar(2_100_000), "2,10 USD")
    }
}
