import XCTest
@testable import Butler

final class TageshilfeTests: XCTestCase {
    private var kalender: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }
    private func zeit(_ tag: Int, _ stunde: Int, _ minute: Int = 0) -> Date {
        kalender.date(from: DateComponents(year: 2026, month: 12, day: tag, hour: stunde, minute: minute))!
    }

    func testEindeutigeTagesvorschlaege() {
        let jetzt = zeit(25, 16)
        XCTAssertEqual(Tageshilfe.vorschlag("Morgen um 9 Uhr anrufen", jetzt: jetzt, kalender: kalender), zeit(26,9))
        XCTAssertEqual(Tageshilfe.vorschlag("Übermorgen 18:30 trainieren", jetzt: jetzt, kalender: kalender), zeit(27,18,30))
        for text in ["Heute um 10 Uhr", "morgen mal einkaufen", "Heute 26:00", "Morgen 12:88", "Morgen 10 Uhr und heute 20 Uhr"] {
            XCTAssertNil(Tageshilfe.vorschlag(text, jetzt: jetzt, kalender: kalender))
        }
    }

    func testUebernahmeMitFristUndSchritt() {
        var a = Merkaufgabe(platz: "eins", titel: "Bestellung", status: "offen", ergebnis: "", quelle: "", anbieter: "")
        a.tag = "2026-12-27"
        a.uhr = "08:30"
        a.gedanke = Gedanke(art: "Aufgabe", titel: a.titel, wann: "", schritt: "Menge prüfen")
        let eintrag = a.tagesentwurf
        XCTAssertEqual(eintrag.faellig, zeit(27,8,30))
        XCTAssertEqual(eintrag.anker, eintrag.faellig)
        XCTAssertEqual(eintrag.naechster, "Menge prüfen")
        XCTAssertEqual(eintrag.quelle, "eins")
        a.tag = nil
        a.uhr = nil
        a.faellig = "26.12.2026 um 17:00 Uhr"
        XCTAssertEqual(a.tagesentwurf.faellig, zeit(26,17))
        a.faellig = "Im Frühjahr"
        XCTAssertNil(a.tagesentwurf.faellig)
        XCTAssertEqual(a.tagesentwurf.quelltermin, "Im Frühjahr")
    }

    func testKalenderfilterFuerStartseite() {
        let jetzt = zeit(25,12)
        let ende = Termin(id: "1", titel: "Früh", beginn: zeit(25,8), ganztags: false, ende: zeit(25,9))
        let tag = Termin(id: "2", titel: "Frei", beginn: zeit(25,0), ganztags: true)
        let bald = Termin(id: "3", titel: "Training", beginn: zeit(25,18), ganztags: false)
        let morgen = Termin(id: "4", titel: "Ausflug", beginn: zeit(26,9), ganztags: false)
        XCTAssertEqual(Tageshilfe.naechsterTermin([ende,tag,bald,morgen], jetzt: jetzt, kalender: kalender), bald)
        XCTAssertNil(Tageshilfe.naechsterTermin([ende,morgen], jetzt: jetzt, kalender: kalender))
    }

    func testHeuteOhneFristKeinVersehentlicherRueckstand() {
        let jetzt = zeit(25,23,59)
        let a = Tagesaufgabe(titel: "Plan", geplantAm: jetzt)
        let plan = Tagesplan(punkte: [a])
        let heute = Tagesauswahl(plan, jetzt: jetzt, kalender: kalender)
        XCTAssertEqual(heute.fokus?.id, a.id)
        XCTAssertNil(heute.fokus?.faellig)
        let morgen = Tagesauswahl(plan, jetzt: zeit(26,0), kalender: kalender)
        XCTAssertNil(morgen.fokus)
        XCTAssertEqual(morgen.eingang, [a])
        XCTAssertTrue(Hinweisfenster().zeiten(plan, jetzt: jetzt, kalender: kalender).isEmpty)
    }

    func testWenigerUnterbrechungenNachWiederholtemAufschub() {
        var a = Tagesaufgabe(titel: "Ware prüfen", faellig: zeit(25, 16))
        a.kurzPausieren(jetzt: zeit(25, 15))
        XCTAssertEqual(a.ruheBis, zeit(25, 15, 15))
        a.kurzPausieren(jetzt: zeit(25, 15, 15))
        XCTAssertEqual(a.ruheBis, zeit(25, 15, 45))
        a.kurzPausieren(jetzt: zeit(25, 15, 45))
        XCTAssertEqual(a.ruheBis, a.faellig)
        XCTAssertEqual(a.faellig, zeit(25,16))
        a.abschliessen(am: zeit(25,16))
        XCTAssertNil(a.aufschuebe)
        XCTAssertNil(a.ruheBis)
    }
}
