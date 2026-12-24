import XCTest
@testable import Butler

/// Runde 4 · Tages-Startblatt: reine Zuordnung von Zustand zu Anzeige. Alle Aufgaben sind erfunden.
final class StartblattTests: XCTestCase {
    private var k: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }
    private func zeit(_ tag: Int, _ stunde: Int, _ minute: Int = 0) -> Date {
        k.date(from: DateComponents(year: 2027, month: 3, day: tag, hour: stunde, minute: minute))!
    }
    private var jetzt: Date { zeit(10, 12) }

    private func plan(_ aufgaben: [Tagesaufgabe]) -> Tagesplan {
        var p = Tagesplan()
        for a in aufgaben { XCTAssertTrue(p.merken(a), a.titel) }
        return p
    }

    private func blatt(_ aufgaben: [Tagesaufgabe] = [], lesbar: Bool = true, netz: Startblatt.Netz = .verbunden,
                       wartend: Int? = 0, abgleichOffen: Bool = false) -> Startblatt {
        Startblatt.bilden(planLesbar: lesbar, plan: plan(aufgaben), netz: netz, wartend: wartend,
                          abgleichOffen: abgleichOffen, jetzt: jetzt, kalender: k)
    }

    private func alleTexte(_ b: Startblatt) -> String {
        ([b.status, b.satz, b.aktionstitel, b.verweis] + b.zeilen.flatMap { [$0.titel, $0.zeit, $0.vorlesen] })
            .joined(separator: "\n")
    }

    func testNaechsteAufgabeUndReihenfolge() {
        let b = blatt([
            Tagesaufgabe(titel: "Ohne Termin A"),
            Tagesaufgabe(titel: "Später heute", faellig: zeit(10, 14, 30)),
            Tagesaufgabe(titel: "Von gestern", faellig: zeit(9, 18)),
            Tagesaufgabe(titel: "Heute früh", faellig: zeit(10, 9)),
            Tagesaufgabe(titel: "Übermorgen", faellig: zeit(12, 9)),
        ])
        XCTAssertEqual(b.eines, .aufgabe)
        XCTAssertEqual(b.satz, "")
        XCTAssertNil(b.aktion)
        XCTAssertEqual(b.zeilen.map(\.titel), ["Von gestern", "Heute früh", "Später heute"])
        XCTAssertEqual(b.zeilen.map(\.zeit), ["seit 9.3.", "09:00 · überfällig", "14:30"])
        XCTAssertEqual(b.zeilen.map(\.ueberfaellig), [true, true, false])
        XCTAssertEqual(b.zeilen.map(\.vorlesen), ["Von gestern, überfällig seit 9.3.", "Heute früh, überfällig seit 09:00 Uhr",
                                                  "Später heute, heute um 14:30 Uhr"])
        XCTAssertEqual(b.weitere, 2)
        XCTAssertEqual(b.verweis, "Mein Tag öffnen · 2 weitere")
    }

    func testHoechstensDreiUndOhneTerminZuletzt() {
        let b = blatt([
            Tagesaufgabe(titel: "B ohne Termin"), Tagesaufgabe(titel: "A ohne Termin"),
            Tagesaufgabe(titel: "Um vier", faellig: zeit(10, 16)),
        ])
        XCTAssertEqual(b.zeilen.map(\.titel), ["Um vier", "A ohne Termin", "B ohne Termin"])
        XCTAssertEqual(b.zeilen[1].zeit, "")
        XCTAssertEqual(b.zeilen[1].vorlesen, "A ohne Termin, ohne Termin")
        XCTAssertEqual(b.weitere, 0)
        XCTAssertEqual(b.verweis, "Mein Tag öffnen")
        let viele = blatt((1...7).map { Tagesaufgabe(titel: "Punkt \($0)", faellig: zeit(10, 12 + $0)) })
        XCTAssertEqual(viele.zeilen.count, Startblatt.hoechstens)
        XCTAssertEqual(viele.weitere, 4)
    }

    func testMitternachtGehoertZuMorgen() {
        let b = blatt([Tagesaufgabe(titel: "Punkt Mitternacht", faellig: zeit(11, 0)),
                       Tagesaufgabe(titel: "Kurz davor", faellig: zeit(10, 23, 59))])
        XCTAssertEqual(b.zeilen.map(\.titel), ["Kurz davor"])
        XCTAssertEqual(b.zeilen[0].zeit, "23:59")
        XCTAssertEqual(b.weitere, 1)
        // Genau jetzt fällig ist nicht überfällig.
        let genau = blatt([Tagesaufgabe(titel: "Genau jetzt", faellig: jetzt)])
        XCTAssertEqual(genau.zeilen[0].zeit, "12:00")
        XCTAssertFalse(genau.zeilen[0].ueberfaellig)
    }

    func testPausiertErledigtArchiviertStehenNicht() {
        var pause = Tagesaufgabe(titel: "Pausiert", faellig: zeit(10, 13)); pause.pausiert = true
        var fertig = Tagesaufgabe(titel: "Erledigt", faellig: zeit(10, 13)); fertig.fertig = true
        var weg = Tagesaufgabe(titel: "Archiviert", faellig: zeit(10, 13)); weg.abgelegt = true
        let b = blatt([pause, fertig, weg])
        XCTAssertEqual(b.eines, .nichtsFaellig)
        XCTAssertEqual(b.satz, "In „Mein Tag“ ist heute nichts fällig.")
        XCTAssertTrue(b.zeilen.isEmpty)
        XCTAssertNil(b.aktion)
        XCTAssertEqual(b.weitere, 0)
        // Nur Archiviertes: Der Plan gilt als leer.
        XCTAssertEqual(blatt([weg]).eines, .leer)
    }

    func testNurSpaeteresIstNichtLeer() {
        let b = blatt([Tagesaufgabe(titel: "Nächste Woche", faellig: zeit(17, 9))])
        XCTAssertEqual(b.eines, .nichtsFaellig)
        XCTAssertEqual(b.verweis, "Mein Tag öffnen · 1 weitere")
        XCTAssertTrue(b.zeilen.isEmpty)
        // Der Satz gilt ausdrücklich nur für „Mein Tag“, nicht für Kalender oder Nova zu Hause.
        XCTAssertTrue(b.satz.contains("In „Mein Tag“"))
    }

    func testLeererPlan() {
        let b = blatt()
        XCTAssertEqual(b.eines, .leer)
        XCTAssertEqual(b.satz, "„Mein Tag“ ist leer.")
        XCTAssertEqual(b.aktion, .ersteAufgabe)
        XCTAssertEqual(b.aktionstitel, "Erste Aufgabe anlegen")
    }

    func testUnlesbarerPlanBehauptetNichts() {
        // Die Aufgaben im Plan dürfen keine Rolle spielen: Er gilt als nicht gelesen.
        let b = blatt([Tagesaufgabe(titel: "Sollte nie erscheinen", faellig: zeit(10, 13))], lesbar: false)
        XCTAssertEqual(b.eines, .unlesbar)
        XCTAssertEqual(b.aktion, .erneutOeffnen)
        XCTAssertEqual(b.aktionstitel, "Erneut öffnen")
        XCTAssertTrue(b.zeilen.isEmpty)
        XCTAssertEqual(b.weitere, 0)
        let text = alleTexte(b)
        for falsch in ["nichts fällig", "ist leer", "Sollte nie erscheinen", "weitere"] {
            XCTAssertFalse(text.contains(falsch), falsch)
        }
        XCTAssertTrue(b.satz.contains("nicht lesen"))
        XCTAssertTrue(b.satz.contains("Ich ändere nichts"))
    }

    func testEntscheidungGehtVorUndUnbekanntSchweigt() {
        let aufgaben = [Tagesaufgabe(titel: "Um eins", faellig: zeit(10, 13))]
        let eine = blatt(aufgaben, wartend: 1)
        XCTAssertEqual(eine.eines, .entscheidung)
        XCTAssertEqual(eine.satz, "Nova wartet auf deine Entscheidung.")
        XCTAssertEqual(eine.aktion, .entscheidungAnsehen)
        XCTAssertEqual(eine.aktionstitel, "Ansehen")
        XCTAssertEqual(eine.zeilen.map(\.titel), ["Um eins"], "Die Aufgaben bleiben darunter stehen")
        XCTAssertEqual(blatt(aufgaben, wartend: 3).satz, "Nova wartet auf 3 Entscheidungen von dir.")
        // Unbekannter Stand der Entscheidungen: keine Aussage, weder „wartet“ noch „nichts wartet“.
        for unbekannt in [blatt(aufgaben, wartend: nil), blatt(wartend: nil), blatt(lesbar: false, wartend: nil)] {
            XCTAssertNotEqual(unbekannt.eines, .entscheidung)
            XCTAssertFalse(alleTexte(unbekannt).contains("Entscheidung"))
        }
        XCTAssertFalse(alleTexte(blatt(aufgaben, wartend: 0)).contains("Entscheidung"))
        // Auch bei unlesbarem Plan bleibt eine bekannte Entscheidung sichtbar.
        let beides = blatt(lesbar: false, wartend: 1)
        XCTAssertEqual(beides.eines, .entscheidung)
        XCTAssertTrue(beides.zeilen.isEmpty)
    }

    func testZustandszeile() {
        XCTAssertEqual(blatt().status, "Verbunden mit Nova zu Hause")
        XCTAssertFalse(blatt().statusIstStoerung)
        XCTAssertEqual(blatt(abgleichOffen: true).status, "Verbunden · Abgleich deiner Aufgaben noch offen")
        let weg = blatt(netz: .nichtErreichbar, abgleichOffen: true)
        XCTAssertEqual(weg.status, "Nova zu Hause antwortet gerade nicht · Mein Tag liegt auf diesem iPhone")
        XCTAssertTrue(weg.statusIstStoerung)
        let offen = blatt(netz: .unbekannt)
        XCTAssertEqual(offen.status, "Verbindung zu Nova zu Hause wird geprüft")
        XCTAssertFalse(offen.statusIstStoerung)
        // Nur ein bestätigter Zustand heißt „Verbunden“.
        for netz in [Startblatt.Netz.nichtErreichbar, .unbekannt] {
            XCTAssertFalse(blatt(netz: netz).status.hasPrefix("Verbunden"))
        }
    }

    func testOhneNetzBleibtDerLokalePlanStehen() {
        let aufgaben = [Tagesaufgabe(titel: "Um eins", faellig: zeit(10, 13))]
        let b = blatt(aufgaben, netz: .nichtErreichbar, wartend: nil)
        XCTAssertEqual(b.eines, .aufgabe)
        XCTAssertEqual(b.zeilen.map(\.titel), ["Um eins"])
    }

    func testKeinAufgabentitelInHinweisenUndHoechstensEineAktion() {
        let geheim = "TITELPROBE-4711"
        let aufgaben = [Tagesaufgabe(titel: geheim, faellig: zeit(10, 13))]
        for b in [blatt(aufgaben), blatt(aufgaben, wartend: 2), blatt(aufgaben, lesbar: false),
                  blatt(aufgaben, netz: .nichtErreichbar, abgleichOffen: true)] {
            for text in [b.status, b.satz, b.aktionstitel, b.verweis] { XCTAssertFalse(text.contains(geheim)) }
            XCTAssertEqual(b.aktion == nil, b.aktionstitel.isEmpty)
            XCTAssertEqual(b.eines == .aufgabe, b.satz.isEmpty, "Entweder ein Satz oder die erste Zeile ist das Eine")
            XCTAssertLessThanOrEqual(b.zeilen.count, Startblatt.hoechstens)
            XCTAssertGreaterThanOrEqual(b.weitere, 0)
        }
    }

    func testAbhakenRuecktNach() {
        var p = plan([Tagesaufgabe(titel: "Erst", faellig: zeit(10, 13)), Tagesaufgabe(titel: "Dann", faellig: zeit(10, 15)),
                      Tagesaufgabe(titel: "Täglich", faellig: zeit(10, 14), wiederholung: .taeglich)])
        func stand() -> Startblatt {
            Startblatt.bilden(planLesbar: true, plan: p, netz: .verbunden, wartend: 0, abgleichOffen: false, jetzt: jetzt, kalender: k)
        }
        XCTAssertEqual(stand().zeilen.map(\.titel), ["Erst", "Täglich", "Dann"])
        var erst = p.punkte.first { $0.titel == "Erst" }!
        erst.abschliessen(am: jetzt, kalender: k)
        XCTAssertTrue(p.merken(erst))
        XCTAssertEqual(stand().zeilen.map(\.titel), ["Täglich", "Dann"])
        // Eine Wiederholung rückt auf den nächsten Tag und steht heute nicht mehr da.
        var serie = p.punkte.first { $0.titel == "Täglich" }!
        serie.abschliessen(am: jetzt, kalender: k)
        XCTAssertTrue(p.merken(serie))
        XCTAssertEqual(stand().zeilen.map(\.titel), ["Dann"])
        XCTAssertEqual(stand().weitere, 1)
        var dann = p.punkte.first { $0.titel == "Dann" }!
        dann.abschliessen(am: jetzt, kalender: k)
        XCTAssertTrue(p.merken(dann))
        XCTAssertEqual(stand().eines, .nichtsFaellig)
    }
}
