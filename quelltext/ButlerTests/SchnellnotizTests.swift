import XCTest
@testable import Butler

final class SchnellnotizTests: XCTestCase {
    private let jetzt = Date(timeIntervalSince1970: 1_798_500_000)

    func testEingangUndMehrdeutigeProjektwahl() {
        var notiz = Schnellnotiz()
        for text in ["JCM 72 Aufbau", "JCM72 anrufen", "Molton bestellen"] {
            let a = notiz.entwurf(text, jetzt: jetzt)
            XCTAssertEqual(a.projekt, .jugendclub)
            XCTAssertNil(a.geplantAm)
            XCTAssertNil(a.faellig)
        }
        XCTAssertEqual(notiz.entwurf("JCM und TTSG", jetzt: jetzt).projekt, .offen)
        notiz.projekt = .offen
        XCTAssertEqual(notiz.entwurf("JCM", jetzt: jetzt).projekt, .offen)
        XCTAssertFalse(notiz.entwurf("   ", jetzt: jetzt).gueltig)
        XCTAssertFalse(notiz.entwurf(String(repeating: "a", count: 161), jetzt: jetzt).gueltig)
    }

    func testZeitNurWennBestaetigtUndNochPassend() throws {
        var notiz = Schnellnotiz()
        let text = "Morgen um 16 Uhr anrufen"
        let datum = try XCTUnwrap(Tageshilfe.vorschlag(text, jetzt: jetzt))
        XCTAssertNil(notiz.entwurf(text, jetzt: jetzt).faellig)
        notiz.termin = datum
        let a = notiz.entwurf(text, jetzt: jetzt)
        XCTAssertEqual(a.faellig, datum)
        XCTAssertEqual(a.anker, datum)
        XCTAssertNil(notiz.entwurf("morgen 17 Uhr anrufen", jetzt: jetzt).faellig)
        XCTAssertNil(notiz.entwurf(text, jetzt: datum).faellig)
        notiz.gesichert(a.id, sitzung: true)
        XCTAssertNil(notiz.termin)
    }

    func testMitschriftBehaeltProjektUndFuehrtKeineZweiteAufgabenliste() throws {
        var notiz = Schnellnotiz()
        var plan = Tagesplan()
        notiz.projekt = .tauchen
        notiz.heute = true
        let a = notiz.entwurf("Website", jetzt: jetzt)
        XCTAssertTrue(plan.merken(a))
        notiz.gesichert(a.id, sitzung: true)
        let b = notiz.entwurf("Molton bestellen", jetzt: jetzt)
        XCTAssertEqual(b.projekt, .tauchen)
        XCTAssertNil(b.geplantAm)
        XCTAssertTrue(plan.merken(b))
        notiz.gesichert(b.id, sitzung: true)
        notiz.gesichert(b.id, sitzung: true)
        XCTAssertEqual(notiz.zeilen(plan).map(\.id), [b.id, a.id])
        var neu = try XCTUnwrap(plan.punkte.first)
        neu.titel = "Webseite ändern"
        XCTAssertTrue(plan.merken(neu))
        XCTAssertEqual(notiz.zeilen(plan).last?.titel, neu.titel)
        notiz.mitschriftLeeren()
        XCTAssertTrue(notiz.zeilen(plan).isEmpty)
        let tag = Tagesauswahl(plan, jetzt: jetzt)
        XCTAssertEqual(tag.fokus?.id, a.id)
        XCTAssertEqual(tag.eingang.first?.id, b.id)
    }

    func testNeuerPunktUnterbrichtDenTimerNicht() {
        var notiz = Schnellnotiz()
        var plan = Tagesplan()
        let a = notiz.entwurf("Website", jetzt: jetzt)
        XCTAssertTrue(plan.merken(a))
        var zeit = Fokuszeit(aufgabe: a.id)
        zeit.umschalten(jetzt)
        plan.fokussieren(zeit)
        notiz.projekt = .arbeit
        notiz.heute = true
        let b = notiz.entwurf("Material holen", jetzt: jetzt)
        XCTAssertTrue(plan.merken(b))
        notiz.gesichert(b.id, sitzung: false)
        XCTAssertEqual(plan.uhr, zeit)
        XCTAssertEqual(Tagesauswahl(plan, jetzt: jetzt).fokus?.id, a.id)
        XCTAssertNil(notiz.projekt)
        XCTAssertFalse(notiz.heute)
        XCTAssertTrue(notiz.zeilen(plan).isEmpty)
    }
}
