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
}
