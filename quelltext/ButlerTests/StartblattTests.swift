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
                       wartend: Int? = 0, abgleichOffen: Bool = false, abgleich: Startblatt.Abgleich? = nil) -> Startblatt {
        Startblatt.bilden(planLesbar: lesbar, plan: plan(aufgaben), netz: netz, wartend: wartend,
                          abgleich: abgleich ?? (abgleichOffen ? .ausstehend : .keiner), jetzt: jetzt, kalender: k)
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

    func testHoechstensDreiUndOhneTerminImEingang() {
        let b = blatt([
            Tagesaufgabe(titel: "B ohne Termin"), Tagesaufgabe(titel: "A ohne Termin"),
            Tagesaufgabe(titel: "Um vier", faellig: zeit(10, 16)),
        ])
        XCTAssertEqual(b.zeilen.map(\.titel), ["Um vier"])
        XCTAssertEqual(b.weitere, 2)
        XCTAssertEqual(b.verweis, "Mein Tag öffnen · 2 weitere")
        let einzeln = Tagesaufgabe(titel: "A ohne Termin")
        let gewaehlt = Tagesplan(punkte: [einzeln], fokus: einzeln.id)
        let mitFokus = Startblatt.bilden(planLesbar: true, plan: gewaehlt, netz: .lokal,
                                         wartend: nil, abgleich: .keiner, jetzt: jetzt, kalender: k)
        XCTAssertEqual(mitFokus.zeilen.first?.zeit, "")
        XCTAssertEqual(mitFokus.zeilen.first?.vorlesen, "A ohne Termin, ohne Termin")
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
            Startblatt.bilden(planLesbar: true, plan: p, netz: .verbunden, wartend: 0, abgleich: .keiner, jetzt: jetzt, kalender: k)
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

    // MARK: Runde 7 · Abgleichstand, Zeitfenster, lokale Öffnung

    private let alleAbgleiche: [Startblatt.Abgleich] = [.keiner, .ausstehend, .ungeklaert, .ohneBeleg, .konflikt, .unlesbar]

    /// „Verbunden“ ohne Zusatz gibt es nur, wenn nichts offen ist. Was sich nicht von selbst klärt, sagt das auch.
    func testAbgleichstandIstNieEineErfolgsaussage() {
        let erfolg = "Verbunden mit Nova zu Hause"
        XCTAssertEqual(blatt(abgleich: .keiner).status, erfolg)
        XCTAssertEqual(blatt(abgleich: .ausstehend).status, "Verbunden · Abgleich deiner Aufgaben noch offen")
        XCTAssertEqual(blatt(abgleich: .ungeklaert).status, "Verbunden · Empfang einer Änderung noch unbestätigt")
        XCTAssertEqual(blatt(abgleich: .ohneBeleg).status, "Verbunden · Ein Empfangsbeleg fehlt. Das klärt sich nicht von selbst.")
        XCTAssertEqual(blatt(abgleich: .konflikt).status, "Verbunden · Abweichender Aufgabenstand. Das klärt sich nicht von selbst.")
        XCTAssertEqual(blatt(abgleich: .unlesbar).status, "Verbunden · Aufgabenstand auf diesem iPhone ungeklärt")
        for a in alleAbgleiche where a != .keiner {
            let b = blatt(abgleich: a)
            XCTAssertNotEqual(b.status, erfolg, "\(a)")
            XCTAssertFalse(b.status.contains("noch offen") && a.brauchtDich, "„noch offen“ verspricht eine Lösung von selbst: \(a)")
            XCTAssertEqual(b.brauchtKlaerung, a == .ohneBeleg || a == .konflikt || a == .unlesbar, "\(a)")
            XCTAssertFalse(b.statusIstStoerung, "Die Verbindung steht: kein Verbindungssymbol bei \(a)")
            XCTAssertEqual(b.status.contains("klärt sich nicht von selbst"), a == .ohneBeleg || a == .konflikt, "\(a)")
        }
        XCTAssertFalse(blatt(abgleich: .keiner).brauchtKlaerung)
    }

    /// Zu jedem offenen Abgleichstand nennt das Blatt den bestehenden Weg unter „Aufgaben“. Ohne offenen Stand keinen.
    func testAbgleichWegFuehrtZuAufgaben() {
        let wege: [(Startblatt.Abgleich, String)] = [
            (.keiner, ""), (.ausstehend, "Aufgaben öffnen"), (.ungeklaert, "Empfang unter Aufgaben prüfen"),
            (.ohneBeleg, "Fehlenden Beleg unter Aufgaben klären"), (.konflikt, "Abweichung unter Aufgaben klären"),
            (.unlesbar, "Aufgabenstand unter Aufgaben prüfen")]
        XCTAssertEqual(wege.count, alleAbgleiche.count)
        for (a, titel) in wege {
            for netz in [Startblatt.Netz.verbunden, .nichtErreichbar, .unbekannt] {
                XCTAssertEqual(blatt(netz: netz, abgleich: a).abgleichWeg, titel, "\(a) \(netz)")
            }
            // Reißt die Verbindung ab, bleibt der Hinweis über den Weg sichtbar, auch wenn die Zeile vom Netz spricht.
            XCTAssertEqual(blatt(netz: .nichtErreichbar, abgleich: a).brauchtKlaerung, a.brauchtDich, "\(a)")
            // In der lokalen Öffnung gibt es „Aufgaben“ nicht. Die eigenen Aufgaben stehen dort direkt darunter.
            XCTAssertEqual(blatt(netz: .lokal, abgleich: a).abgleichWeg, "", "\(a)")
            XCTAssertFalse(blatt(netz: .lokal, abgleich: a).brauchtKlaerung, "\(a)")
        }
        // Der Weg ist nie „das Eine“ und verdrängt weder die Entscheidung noch die nächste Aufgabe.
        let aufgaben = [Tagesaufgabe(titel: "Um eins", faellig: zeit(10, 13))]
        let mit = blatt(aufgaben, wartend: 1, abgleich: .konflikt)
        XCTAssertEqual(mit.eines, .entscheidung)
        XCTAssertEqual(mit.aktion, .entscheidungAnsehen)
        XCTAssertEqual(mit.zeilen.map(\.titel), ["Um eins"])
        XCTAssertEqual(mit.abgleichWeg, "Abweichung unter Aufgaben klären")
        let ohne = blatt(aufgaben, abgleich: .ohneBeleg)
        XCTAssertEqual(ohne.eines, .aufgabe)
        XCTAssertNil(ohne.aktion, "Das Blatt selbst hat keine Aktion für den Abgleich: nur der Weg")
    }

    func testAbgleichstandAusDemAufgabenbuch() {
        func eintrag(_ platz: String) -> Eigenstand {
            Eigenstand(platz: platz, titel: "Probe " + platz, status: "fertig", tag: "", uhr: "", version: "eins")
        }
        func buch(_ phasen: [String]) -> Aufgabenbuch {
            var b = Aufgabenbuch()
            for (i, phase) in phasen.enumerated() {
                b.liste.append(eintrag("p\(i)"))
                b.ausgang.append(Aenderung(nummer: "n\(i)", ziel: eintrag("p\(i)"), phase: phase))
            }
            return b
        }
        func stand(_ b: Aufgabenbuch?, erwartet: Bool = true, ohne: Set<String> = []) -> Startblatt.Abgleich {
            Startblatt.abgleich(buch: b, erwartet: erwartet, ohneBeleg: ohne)
        }
        XCTAssertEqual(stand(buch([])), .keiner)
        XCTAssertEqual(stand(buch(["lokal"])), .ausstehend)
        XCTAssertEqual(stand(buch(["lokal", "versucht"])), .ungeklaert)
        XCTAssertEqual(stand(buch(["versucht"]), ohne: ["n0"]), .ohneBeleg)
        XCTAssertEqual(stand(buch(["versucht"]), ohne: ["fremd"]), .ungeklaert, "Ein Beleg zu einer anderen Nummer zählt nicht")
        XCTAssertEqual(stand(buch(["lokal", "versucht", "konflikt"]), ohne: ["n1"]), .konflikt)
        // Fehlt die Ablage, obwohl es sie geben muss, ist der Stand unbekannt und nie „nichts offen“.
        XCTAssertEqual(stand(nil), .unlesbar)
        XCTAssertEqual(stand(nil, erwartet: false), .keiner)
    }

    /// Die Karte „Heute“ hängt nicht mehr an der Uhrzeit. Kalender, Erinnerungen und Vorlesen bleiben bei 8 bis 22 Uhr.
    func testZugangZuJederUhrzeitUndLokal() {
        for (stunde, minute, hell) in [(0, 0, false), (7, 59, false), (8, 0, true), (21, 59, true), (22, 0, false), (23, 30, false)] {
            let t = zeit(10, stunde, minute)
            XCTAssertEqual(Tageszugang.ueberblick(t, k), hell, "\(stunde):\(minute)")
            XCTAssertEqual(Tageszugang.ueberblick(t, k), Morgenblick.offen(t, k), "dieselbe Grenze wie bisher")
            XCTAssertNil(hell ? nil : Morgenblick.text(jetzt: t, termine: [], erinnerungen: [], kalender: k),
                         "Außerhalb entsteht wie bisher kein Überblickstext")
        }
        XCTAssertTrue(Tageszugang.karte(vorn: true, angemeldet: true))
        XCTAssertFalse(Tageszugang.karte(vorn: false, angemeldet: true), "Im Hintergrund steht nichts da")
        XCTAssertFalse(Tageszugang.karte(vorn: true, angemeldet: false), "Ohne Anmeldung keine Karte im Gespräch")
        // Der Plan ist nur nach Anmeldung oder nach der lokalen Öffnung mit Face ID offen.
        XCTAssertFalse(Tageszugang.planOffen(angemeldet: false, lokalGeoeffnet: false))
        XCTAssertTrue(Tageszugang.planOffen(angemeldet: true, lokalGeoeffnet: false))
        XCTAssertTrue(Tageszugang.planOffen(angemeldet: false, lokalGeoeffnet: true))
        // Früh und spät zeigt das Blatt dieselben Aufgaben, Überfälliges eingeschlossen.
        let aufgaben = [Tagesaufgabe(titel: "Von gestern", faellig: zeit(9, 18)), Tagesaufgabe(titel: "Spät", faellig: zeit(10, 23))]
        for (stunde, minute) in [(7, 30), (22, 30)] {
            let b = Startblatt.bilden(planLesbar: true, plan: plan(aufgaben), netz: .verbunden, wartend: 0, abgleich: .keiner,
                                      jetzt: zeit(10, stunde, minute), kalender: k)
            XCTAssertEqual(b.zeilen.map(\.titel), ["Von gestern", "Spät"])
            XCTAssertEqual(b.zeilen.map(\.ueberfaellig), [true, false])
        }
    }

    func testLokaleOeffnungOhneNovaServer() {
        let geheim = "TITELPROBE-4711"
        let aufgaben = [Tagesaufgabe(titel: geheim, faellig: zeit(9, 18)), Tagesaufgabe(titel: "Ohne Termin")]
        for a in alleAbgleiche {
            let b = blatt(aufgaben, netz: .lokal, wartend: nil, abgleich: a)
            XCTAssertEqual(b.status, "Ohne Nova zu Hause geöffnet · Mein Tag liegt auf diesem iPhone")
            XCTAssertFalse(b.status.contains("Verbunden"))
            XCTAssertTrue(b.statusIstStoerung)
            XCTAssertEqual(b.eines, .aufgabe)
            XCTAssertNil(b.aktion)
            XCTAssertEqual(b.zeilen.map(\.titel), [geheim])
            XCTAssertEqual(b.weitere, 1)
            let tag = Tagesauswahl(plan(aufgaben), jetzt: jetzt, kalender: k)
            XCTAssertEqual(tag.eingang.map(\.titel), ["Ohne Termin"])
            XCTAssertEqual(tag.heute.map(\.titel), [geheim])
            XCTAssertEqual(b.zeilen.first?.vorlesen, geheim + ", überfällig seit 9.3.")
            for text in [b.status, b.satz, b.aktionstitel, b.verweis, b.abgleichWeg] { XCTAssertFalse(text.contains(geheim)) }
        }
        XCTAssertEqual(blatt(netz: .lokal, wartend: nil).satz, "„Mein Tag“ ist leer.")
        XCTAssertEqual(blatt(aufgaben, lesbar: false, netz: .lokal, wartend: nil).eines, .unlesbar)
        // Kein Aufgabentitel in irgendeinem Hinweis, in keinem Abgleichstand und keinem Netzstand.
        for a in alleAbgleiche {
            for netz in [Startblatt.Netz.verbunden, .nichtErreichbar, .unbekannt, .lokal] {
                let b = blatt(aufgaben, netz: netz, abgleich: a)
                for text in [b.status, b.satz, b.aktionstitel, b.verweis, b.abgleichWeg] { XCTAssertFalse(text.contains(geheim)) }
            }
        }
    }
}
