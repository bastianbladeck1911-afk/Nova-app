// Tests der Rechenteile (Auftrag 023 und 025): Menü, Gespräch, Gruß, Erlaubnis-Texte, Dashboard-Regeln,
// Geburtstage, Kacheln der Haussteuerung, Koppeln, Form der Nachrichten.
// Diese Datei braucht kein iPhone: Sie läuft auch am Mini-PC (tests/app023/pruefen.sh) und in der Bauumgebung.
// Alle Werte sind erfundene Testwerte.
import Foundation
import XCTest
@testable import Butler

final class GedankenTests: XCTestCase {
    let aufgabe = Gedanke(art: "Aufgabe", titel: "Regal aufbauen", wann: "Freitag", schritt: "Werkzeug bereitlegen.")
    let idee = Gedanke(art: "Idee", titel: "Malen", wann: "", schritt: "Stifte suchen.")

    private var basis: MeineBasis {
        MeineBasis(sitzung: "probe", beleg: "eins", konten: [], andere: [], aufgaben: [],
                   anbieter: "aus", ruhe: "normal", hinweis: "", verbrauch: 0,
                   grenze: 0, kosten: 0, sicherung: false, still: true, eingeschraenkt: false)
    }

    func testPersoenlicheAuswahl() {
        var karte = Entwurf(punkte: [aufgabe, idee])
        XCTAssertTrue(karte.gueltig)
        XCTAssertEqual(karte.zeilen.count, 2)
        XCTAssertTrue(karte.lesetext.contains("Werkzeug"))
        XCTAssertTrue(karte.kontext.contains("Malen"))
        karte.entferne(1)
        XCTAssertFalse(karte.kontext.contains("Malen"))
        karte.punkte[0].wann = "Samstag"
        let w = karte.plan(basis, .ja)?.wunsch
        XCTAssertEqual(w?.aktion, "karte_ja")
        XCTAssertEqual(w?.beleg, basis.beleg)
        XCTAssertTrue(w?.paket?.contains("Samstag") == true)
        XCTAssertFalse(w?.paket?.contains("Freitag") == true)
        XCTAssertFalse(w?.paket?.contains("Malen") == true)
    }

    func testRueckfrageBleibtOffen() {
        var karte = Entwurf(punkte: [idee], frage: "Was fehlt?", ursprung: "Bild und noch etwas")
        XCTAssertTrue(karte.kontext.contains("Bild und noch etwas"))
        XCTAssertTrue(karte.plan(basis, .ja) == nil)
        karte.frage = ""
        XCTAssertFalse(karte.kontext.contains("Bild und noch etwas"))
        XCTAssertEqual(karte.plan(basis, .spaeter)?.wunsch.aktion, "karte_spaeter")
        karte.platz = "probe"
        XCTAssertEqual(karte.plan(basis, .nein)?.wunsch.wahl, "probe")
        XCTAssertTrue(karte.plan(basis, .nein)?.wunsch.paket == nil)
    }

    func testZweiGleicheUndUngueltigePunkte() {
        var karte = Entwurf(punkte: [idee, idee])
        XCTAssertFalse(karte.gueltig)
        karte.entferne(1)
        karte.punkte[0].art = "Ausführen"
        XCTAssertFalse(karte.gueltig)
        karte.punkte = [aufgabe]
        karte.punkte[0].schritt = ""
        XCTAssertFalse(karte.gueltig)
        XCTAssertTrue(karte.plan(basis, .ja) == nil)
        karte.punkte = [aufgabe]
        karte.punkte[0].titel = "Zwei\nZeilen"
        XCTAssertFalse(karte.gueltig)
        XCTAssertEqual(Gedanke.vergleich("Straße"), Gedanke.vergleich("STRASSE"))
    }

    func testSprachpausenUndBefehle() {
        XCTAssertEqual(Entwurf.befehl("Stopp!"), "stopp")
        XCTAssertEqual(Entwurf.befehl(" Anders. "), "anders")
        XCTAssertEqual(Entwurf.befehl("Vergiss den letzten Punkt."), "vergiss den letzten punkt")
        XCTAssertEqual(Diktat.zusammen(vorher: "Regal", gesprochen: "am Freitag"), "Regal am Freitag")
    }
}

final class FundamentTests: XCTestCase {
    private func stand(_ anbieter: String, _ benutzt: Int, _ kosten: Int = 0) -> MeineBasis {
        MeineBasis(sitzung: "probe", beleg: "eins", konten: [], andere: [], aufgaben: [],
                   anbieter: anbieter, ruhe: "normal", hinweis: "", verbrauch: benutzt,
                   grenze: 5, kosten: kosten, sicherung: false, still: true, eingeschraenkt: false)
    }

    func testKostenUndPausen() {
        XCTAssertTrue(stand("kurz", 4).kannZaehlen)
        XCTAssertTrue(stand("satz", 0).kannZaehlen)
        XCTAssertFalse(stand("aus", 0).kannZaehlen)
        XCTAssertFalse(stand("unbekannt", 0).kannZaehlen)
        XCTAssertFalse(stand("kurz", 5).kannZaehlen)
        XCTAssertFalse(stand("kurz", 0, 1).kannZaehlen)
        XCTAssertEqual(stand("satz", 7).rest, 0)
    }

    func testFolgtDerAuswahl() {
        let basis = stand("satz", 3)
        let plan = BasisPlan(basis, "Testkalender trennen?", "trennen", "kalender")
        XCTAssertEqual(plan.wunsch.sitzung, basis.sitzung)
        XCTAssertEqual(plan.wunsch.beleg, basis.beleg)
        XCTAssertEqual(plan.wunsch.aktion, "trennen")
        XCTAssertEqual(plan.wunsch.wahl, "kalender")
        XCTAssertEqual(plan.wunsch.titel, "")
        XCTAssertEqual(basis.aufSeite(.ki), "Ganzer Satz")
    }

    func testLeserecht() {
        let konto = ProbeKonto(name: "post", titel: "Testpost", verbunden: true, lesen: false)
        XCTAssertEqual(konto.stand, "Lesen pausiert")
        let aufgabe = Merkaufgabe(platz: "eins", titel: "Probe", status: "wartet",
                                 ergebnis: "", quelle: "", anbieter: "")
        XCTAssertTrue(aufgabe.offen)
        XCTAssertEqual(MeineSeite.allCases.count, 4)
    }
}

final class HintergrundTests: XCTestCase {
    private func eintrag(_ takt: String, _ minuten: Int?, _ ergebnis: String = "gruen") -> StandGesamt.Hintergrund.Eintrag {
        StandGesamt.Hintergrund.Eintrag(kennung: "x", name: "Test", takt: takt, ki: "nein", ergebnis: ergebnis, vor_minuten: minuten)
    }

    func testLetzterLaufInAlltagsworten() {
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("jede Minute", 0)), "gerade eben")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("jede Minute", 7)), "vor 7 Min.")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("alle 3 Stunden", 130)), "vor 2 Std.")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("alle 3 Stunden", 60 * 24)), "vor 1 Tag")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("alle 3 Stunden", 60 * 24 * 3)), "vor 3 Tagen")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("läuft dauernd", nil)), "läuft")
        XCTAssertEqual(HintergrundRechnung.letzterLauf(eintrag("jede Minute", nil)), "noch kein Lauf bekannt")
    }

    func testErgebnisWorteUndSymbole() {
        XCTAssertEqual(HintergrundRechnung.ergebnis("gruen"), "In Ordnung")
        XCTAssertEqual(HintergrundRechnung.ergebnis("gelb"), "Achtung")
        XCTAssertEqual(HintergrundRechnung.ergebnis("rot"), "Fehler")
        XCTAssertEqual(HintergrundRechnung.ergebnis("lila"), "Unbekannt")
        XCTAssertEqual(HintergrundRechnung.symbol("rot"), "xmark.octagon.fill")
        XCTAssertEqual(HintergrundRechnung.symbol("lila"), "questionmark.circle")
    }

    func testKontingentUndZusammenfassung() {
        XCTAssertEqual(HintergrundRechnung.kontingent("ja"), "Braucht Kontingent: ja")
        XCTAssertEqual(HintergrundRechnung.kontingent("nein"), "Braucht kein Kontingent")
        XCTAssertEqual(HintergrundRechnung.kontingent("unklar"), "Kontingent: noch nicht geklärt")
        let liste = [eintrag("jede Minute", 1), eintrag("jede Minute", 1, "gelb"), eintrag("jede Minute", 1, "rot")]
        XCTAssertEqual(HintergrundRechnung.zusammenfassung(liste), "1 von 3 in Ordnung")
    }

    func testStandOhneHintergrundWirdGelesen() {
        let json = #"{"aktualisiert":"16.12.2026 10:00","veraltet":false,"hintergrund":{"liste":[{"kennung":"takt","name":"Takt","takt":"alle 10 Minuten","ki":"ja","ergebnis":"gruen","vor_minuten":3}]}}"#
        let stand = try? JSONDecoder().decode(StandGesamt.self, from: Data(json.utf8))
        XCTAssertEqual(stand?.hintergrund?.liste.first?.vor_minuten, 3)
        let ohne = try? JSONDecoder().decode(StandGesamt.self, from: Data(#"{"aktualisiert":"x","veraltet":false}"#.utf8))
        XCTAssertNotNil(ohne)
        XCTAssertNil(ohne?.hintergrund)
    }
}

final class LaborTests: XCTestCase {
    func testBalkenSkalierenAufDieKurveSelbst() {
        let b = LaborRechnung.balken([200, 100, 300])
        XCTAssertEqual(b.count, 3)
        XCTAssertEqual(b[0].hoehe, 0.5)
        XCTAssertEqual(b[1].hoehe, 0.0)
        XCTAssertEqual(b[2].hoehe, 1.0)
    }

    func testGleichbleibendeKurveIstFlach() {
        XCTAssertEqual(LaborRechnung.balken([200, 200]).map { $0.hoehe }, [0.5, 0.5])
        XCTAssertTrue(LaborRechnung.balken([]).isEmpty)
    }

    func testEuroUndProzentMitKomma() {
        XCTAssertEqual(LaborRechnung.euro(262.9), "262,90 €")
        XCTAssertEqual(LaborRechnung.prozent(-27.66), "-27,66 %")
        XCTAssertEqual(LaborRechnung.prozent(31.45), "31,45 %")
    }

    func testHinweisStehtFestImCode() {
        XCTAssertEqual(LaborRechnung.hinweis, "Nur Spielgeld, rückblickend, kein Rat, kein Beweis")
    }

    func testReihenfolgeBleibtDerDienstReihenfolge() {
        let a = (["Nichtstun", "Trend"]).map { StandGesamt.Labor.Ansatz(name: $0, kurve: [200, 210], ende: 210, rendite: 5, rueckgang: 0) }
        XCTAssertEqual(LaborRechnung.reihenfolge(a).map { $0.name }, ["Nichtstun", "Trend"])      // nie nach Ergebnis sortieren
    }
}

final class MenueTests: XCTestCase {
    func testMenueHatSiebenBereicheInReihenfolge() {
        XCTAssertEqual(Bereich.allCases.map { $0.titel }, ["Stand", "Dashboard", "Haussteuerung", "Browser", "Trading-Lab", "Hintergrundaufgaben", "Einstellungen"])
    }

    func testNurProjekteHabenNochKeinenInhalt() {
        XCTAssertNotNil(Bereich.projekte.nochNichtVerbunden)
        XCTAssertNil(Bereich.haus.nochNichtVerbunden)
        XCTAssertNil(Bereich.dashboard.nochNichtVerbunden)
        XCTAssertNil(Bereich.einstellungen.nochNichtVerbunden)
    }

    func testJederBereichHatTitelUndSymbol() {
        for bereich in Bereich.allCases {
            XCTAssertFalse(bereich.titel.isEmpty)
            XCTAssertFalse(bereich.untertitel.isEmpty)
            XCTAssertFalse(bereich.symbol.isEmpty)
        }
    }

    func testAussehenKenntDreiWahlen() {
        XCTAssertEqual(Aussehen.allCases.map { $0.titel }, ["Automatisch", "Hell", "Dunkel"])
        XCTAssertEqual(Aussehen(rawValue: "automatisch"), .automatisch)
        XCTAssertNil(Aussehen(rawValue: "bunt"))
    }
}

final class GespraechTests: XCTestCase {
    private func beitrag(_ nr: Int, _ wer: String = "nutzer") -> Beitrag {
        Beitrag(nr: nr, wer: wer, text: "Testsatz \(nr)", zeit: 1_000 + nr)
    }

    func testTextBleibtVollstaendig() {
        XCTAssertEqual(Gespraech.bereinigt("  Testsatz eins \n"), "Testsatz eins")
        XCTAssertEqual(Gespraech.bereinigt("  \n\t "), "")
        let lang = String(repeating: "Wort ", count: 2399) + "Ende!"
        XCTAssertEqual(Gespraech.bereinigt(lang), lang)
        XCTAssertTrue(Gespraech.passt(lang))
        XCTAssertFalse(Gespraech.passt(lang + "ä"))
        XCTAssertEqual(Gespraech.bereinigt(lang + "ä"), lang + "ä")
        XCTAssertFalse(Gespraech.passt(lang + "\u{301}"))
        XCTAssertEqual(Gespraech.hoechstlaenge, Vertrag.textHoechstens)
    }

    func testPauseUndZwischenstaende() {
        var d = DiktatVerlauf()
        d.uebernehmen("Ein")
        d.uebernehmen("Ein Test")
        d.uebernehmen("Ein Test für heute.")
        d.uebernehmen("Ein Test")
        d.uebernehmen("")
        d.uebernehmen("heute.")
        XCTAssertEqual(d.text, "Ein Test für heute.")
        d.uebernehmen("Und")
        d.uebernehmen("Und später ins Tal")
        d.uebernehmen("Und später ins Bad.")
        d.uebernehmen("Und später ins Bad.")
        XCTAssertEqual(d.text, "Ein Test für heute. Und später ins Bad.")
        XCTAssertEqual(Diktat.zusammen(vorher: "Schon getippt.", gesprochen: d.text),
                       "Schon getippt. Ein Test für heute. Und später ins Bad.")
    }

    func testCedarUndErsatz() {
        var ton = Data("RIFF0000WAVE".utf8)
        ton.append(Data(repeating: 0, count: 40))
        let antwort = SprachAntwort(status: "ok", ton: ton)
        let roh = try! JSONEncoder().encode(antwort)
        let daten = try! JSONDecoder().decode(SprachAntwort.self, from: roh)
        XCTAssertTrue(daten.spielbar)
        XCTAssertEqual(daten.ton, ton)
        for grund in ["reserve", "tag", "kurz", "fehlt", "privat", "lokal", "unbekannt"] {
            let ersatz = SprachAntwort(status: grund, ton: ton)
            XCTAssertFalse(ersatz.spielbar)
            XCTAssertTrue(ersatz.hinweis.contains("iPhone"))
        }
        XCTAssertFalse(SprachAntwort(status: "ok", ton: Data()).spielbar)
        XCTAssertTrue(SprachAntwort(status: "reserve", ton: Data()).hinweis.contains("Guthaben"))
    }

    func testUmgeschriebeneWorte() {
        for (alt, neu) in [
            ("Ich möchte das Regal auf bauen", "Ich möchte das Regal aufbauen."),
            ("Das kostet zwei tausend Euro", "Das kostet 2000 Euro."),
            ("Mir", "Wir fahren morgen."),
            ("Ihr könnt", "Wir können heute."),
            ("Am Montag in Bern treffen wir uns dann wieder am Bahnhof",
             "Am Montag in Bremen treffen wir uns dann wieder am Bahnhof.")
        ] {
            var d = DiktatVerlauf()
            d.uebernehmen(alt, von: 0.1, bis: 3)
            d.uebernehmen(neu, von: 0.1, bis: 3.2)
            XCTAssertEqual(d.text, neu)
        }
        var d = DiktatVerlauf()
        d.uebernehmen("Ich möchte das Regal auf bauen")
        d.uebernehmen("Ich möchte das Regal aufbauen")
        XCTAssertEqual(d.text, "Ich möchte das Regal aufbauen")
        d.uebernehmen("Dann")
        XCTAssertEqual(d.text, "Ich möchte das Regal aufbauen Dann")
    }

    func testGleichesWortAmWechsel() {
        var d = DiktatVerlauf()
        d.uebernehmen("Zuerst nein nein", von: 0.1, bis: 43.5)
        d.naechsterAbschnitt(mitUeberlappung: true, wechselBei: 43)
        d.uebernehmen("Nein nein nein weiter", von: 0.1, bis: 2, wortzeiten: [0.1, 0.6, 0.9, 1.4])
        XCTAssertEqual(d.text, "Zuerst nein nein nein nein weiter")
        d.naechsterAbschnitt(mitUeberlappung: true, wechselBei: 43)
        d.uebernehmen("Weiter geht es", von: 1, bis: 2, wortzeiten: [1, 1.3, 1.8])
        XCTAssertEqual(d.text, "Zuerst nein nein nein nein weiter Weiter geht es")
    }

    func testWiederholungMitPause() {
        var d = DiktatVerlauf()
        d.uebernehmen("Ja.", von: 0.1, bis: 0.7)
        d.uebernehmen("Ja.", von: 3.2, bis: 3.8)
        d.uebernehmen("Ja. Weiter.", von: 3.2, bis: 5.2)
        XCTAssertEqual(d.text, "Ja. Ja. Weiter.")
    }

    func testVieleAbschnitteMitUebergang() {
        var d = DiktatVerlauf()
        d.uebernehmen("Der Start")
        var erwartet = "Der Start"
        for i in 1...40 {
            d.naechsterAbschnitt(mitUeberlappung: true)
            let vorher = i == 1 ? "Start" : "Teil \(i - 1)."
            let satz = String(repeating: "Wir gehen am Fluss entlang. ", count: 8) + "Teil \(i)."
            d.uebernehmen(vorher)
            d.uebernehmen(vorher + " " + satz)
            erwartet += " " + satz
            XCTAssertEqual(d.text, erwartet)
        }
        d.naechsterAbschnitt(mitUeberlappung: false)
        d.uebernehmen("Letzter Satz.")
        XCTAssertEqual(d.text, erwartet + " Letzter Satz.")
    }

    func testVerlaufWirdGeordnetUndJedeNummerNurEinmal() {
        var gespraech = Gespraech()
        XCTAssertEqual(gespraech.aeltesteNummer, 0)
        gespraech.uebernehmen(Verlauf(beitraege: [beitrag(5), beitrag(6, "nova")], mehr: true))
        XCTAssertTrue(gespraech.mehrAeltere)
        gespraech.aufnehmen([beitrag(8, "nova"), beitrag(7), beitrag(6, "nova")])
        XCTAssertEqual(gespraech.beitraege.map { $0.nr }, [5, 6, 7, 8])
        XCTAssertEqual(gespraech.aeltesteNummer, 5)
        gespraech.uebernehmen(Verlauf(beitraege: [beitrag(3), beitrag(4, "nova")], mehr: false), aeltere: true)
        XCTAssertEqual(gespraech.beitraege.map { $0.nr }, [3, 4, 5, 6, 7, 8])
        XCTAssertFalse(gespraech.mehrAeltere)
        XCTAssertTrue(gespraech.beitraege[1].vonNova)
        XCTAssertFalse(gespraech.beitraege[0].vonNova)
        gespraech.leeren()
        XCTAssertTrue(gespraech.beitraege.isEmpty)
    }

    func testDiktatHaengtAnOderLaesstStehen() {
        XCTAssertEqual(Diktat.zusammen(vorher: "", gesprochen: "Hallo Test"), "Hallo Test")
        XCTAssertEqual(Diktat.zusammen(vorher: "Schon da ", gesprochen: " und mehr "), "Schon da und mehr")
        XCTAssertEqual(Diktat.zusammen(vorher: "Bleibt so ", gesprochen: "  "), "Bleibt so ")
    }

    func testGrussNachStunde() {
        XCTAssertEqual(Tageszeit.gruss(stunde: 5), "Guten Morgen.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 10), "Guten Morgen.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 11), "Hallo.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 17), "Hallo.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 18), "Guten Abend.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 22), "Guten Abend.")
        XCTAssertEqual(Tageszeit.gruss(stunde: 23), "Noch wach?")
        XCTAssertEqual(Tageszeit.gruss(stunde: 0), "Noch wach?")
        XCTAssertEqual(Tageszeit.gruss(stunde: 4), "Noch wach?")
    }
}

final class ErlaubnisTextTests: XCTestCase {
    func testEsSindGenauSiebenErlaubnisse() {
        XCTAssertEqual(ErlaubnisArt.allCases.map { $0.rawValue },
                       ["kalender", "erinnerungen", "kontakte", "fotos", "mikrofon", "sprache", "kamera"])
    }

    func testJedeErlaubnisErklaertSichGanz() {
        for art in ErlaubnisArt.allCases {
            XCTAssertFalse(art.titel.isEmpty)
            XCTAssertFalse(art.symbol.isEmpty)
            XCTAssertTrue(art.wozu.count > 20, art.rawValue)
            XCTAssertTrue(art.grenze.count > 20, art.rawValue)
            XCTAssertTrue(art.zuruecknehmen.contains(art.titel), art.rawValue)
            XCTAssertTrue(art.infoSchluessel.hasPrefix("NS") && art.infoSchluessel.hasSuffix("UsageDescription"), art.rawValue)
        }
        XCTAssertEqual(Set(ErlaubnisArt.allCases.map { $0.infoSchluessel }).count, 7)
    }

    func testNurErlaubtUndAuswahlSindLesbar() {
        XCTAssertTrue(ErlaubnisStand.erlaubt.lesbar)
        XCTAssertTrue(ErlaubnisStand.auswahl.lesbar)
        XCTAssertFalse(ErlaubnisStand.offen.lesbar)
        XCTAssertFalse(ErlaubnisStand.abgelehnt.lesbar)
        XCTAssertFalse(ErlaubnisStand.gesperrt.lesbar)
    }
}

final class UebersichtTests: XCTestCase {
    private var kalender: Calendar {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "Europe/Berlin")!
        k.locale = Locale(identifier: "de_DE")
        return k
    }

    private func tag(_ tag: Int, _ stunde: Int, _ minute: Int = 0) -> Date {
        kalender.date(from: DateComponents(year: 2030, month: 3, day: tag, hour: stunde, minute: minute))!
    }

    func testTermineFruehesterZuerstMaxFuenf() {
        let alle = (1...8).map { Termin(id: "t\($0)", titel: "Probe \($0)", beginn: tag(20 - $0, 9), ganztags: false) }
        let gezeigt = Uebersicht.naechste(alle)
        XCTAssertEqual(gezeigt.map { $0.id }, ["t8", "t7", "t6", "t5", "t4"])
        XCTAssertEqual(Uebersicht.rest(gesamt: alle.count), "und 3 weitere Einträge")
        XCTAssertEqual(Uebersicht.rest(gesamt: 6), "und 1 weiterer Eintrag")
        XCTAssertNil(Uebersicht.rest(gesamt: 5))
        XCTAssertNil(Uebersicht.rest(gesamt: 0))
    }

    func testGeburtstageStehenNurEinmalDa() {
        let alle = [
            Termin(id: "a", titel: "Geburtstag Testperson", beginn: tag(10, 0), ganztags: true),
            Termin(id: "b", titel: " geburtstag testperson ", beginn: tag(10, 0), ganztags: true),      // zweiter Kalender
            Termin(id: "c", titel: "Geburtstag Testperson", beginn: tag(11, 0), ganztags: true),        // anderer Tag
            Termin(id: "d", titel: "Geburtstag Andere", beginn: tag(10, 0), ganztags: true),            // anderer Name
            Termin(id: "e", titel: "Probe", beginn: tag(10, 9), ganztags: false),
            Termin(id: "f", titel: "Probe", beginn: tag(10, 9), ganztags: false),                       // mit Uhrzeit: bleibt
            Termin(id: "g", titel: "Geburtstag Testperson", beginn: tag(10, 0), ganztags: true),
        ]
        XCTAssertEqual(Uebersicht.ohneDoppelte(alle, kalender: kalender).map { $0.id }, ["a", "c", "d", "e", "f"])
        XCTAssertEqual(Uebersicht.ohneDoppelte([], kalender: kalender).count, 0)
    }

    func testGeburtstagInZweiWortlautenEinmal() {
        let alle = [Termin(id: "a", titel: "Geburtstag von Anna Muster", beginn: tag(10, 0), ganztags: true),
                    Termin(id: "b", titel: "Anna Musters 30. Geburtstag", beginn: tag(10, 0), ganztags: true),
                    Termin(id: "c", titel: "Anna", beginn: tag(10, 0), ganztags: true),
                    Termin(id: "d", titel: "Bernd hat Geburtstag", beginn: tag(10, 0), ganztags: true),
                    Termin(id: "e", titel: "Urlaub", beginn: tag(10, 0), ganztags: true)]
        XCTAssertEqual(Uebersicht.ohneDoppelte(alle, kalender: kalender).map { $0.id }, ["a", "d", "e"])
    }

    func testErinnerungenMitDatumZuerst() {
        let alle = [Aufgabe(id: "c", titel: "Zebra", faellig: nil), Aufgabe(id: "a", titel: "spät", faellig: tag(12, 8)),
                    Aufgabe(id: "d", titel: "apfel", faellig: nil), Aufgabe(id: "b", titel: "früh", faellig: tag(10, 8))]
        XCTAssertEqual(Uebersicht.offene(alle).map { $0.id }, ["b", "a", "d", "c"])
    }

    func testGleichDranIstNaechsterBeginn() {
        let jetzt = tag(10, 12)
        let alle = [Termin(id: "laeuft", titel: "A", beginn: tag(10, 11), ganztags: false),
                    Termin(id: "ganz", titel: "B", beginn: tag(11, 0), ganztags: true),
                    Termin(id: "spaeter", titel: "C", beginn: tag(11, 9), ganztags: false),
                    Termin(id: "gleich", titel: "D", beginn: tag(10, 15), ganztags: false)]
        XCTAssertEqual(Uebersicht.gleichDran(alle, jetzt: jetzt), "gleich")
        XCTAssertNil(Uebersicht.gleichDran([], jetzt: jetzt))
    }

    /// Beginnen zwei Termine gleichzeitig, meint „gleich dran“ den, der in der Liste oben steht (Nachtrag Zero, 14.12.).
    func testGleichDranMeintDenErstenDerListe() {
        let jetzt = tag(10, 12)
        let zahnarzt = Termin(id: "eins", titel: "Zahnarzt", beginn: tag(10, 15), ganztags: false)
        let anruf = Termin(id: "zwei", titel: "Anruf", beginn: tag(10, 15), ganztags: false)
        let spaeter = Termin(id: "drei", titel: "Aaa", beginn: tag(10, 16), ganztags: false)
        for alle in [[zahnarzt, anruf, spaeter], [anruf, zahnarzt, spaeter], [spaeter, zahnarzt, anruf]] {
            XCTAssertEqual(Uebersicht.naechste(alle).map(\.id), ["zwei", "eins", "drei"])
            XCTAssertEqual(Uebersicht.gleichDran(alle, jetzt: jetzt), Uebersicht.naechste(alle).first?.id)
        }
        // Gleicher Beginn und gleicher Titel: die Kennung entscheidet, in Liste und Markierung gleich.
        let doppelt = [Termin(id: "b", titel: "Gleich", beginn: tag(10, 15), ganztags: false),
                       Termin(id: "a", titel: "Gleich", beginn: tag(10, 15), ganztags: false)]
        XCTAssertEqual(Uebersicht.naechste(doppelt).map(\.id), ["a", "b"])
        XCTAssertEqual(Uebersicht.gleichDran(doppelt, jetzt: jetzt), "a")
        XCTAssertEqual(Uebersicht.gleichDran(Array(doppelt.reversed()), jetzt: jetzt), "a")
    }

    func testWannSagtHeuteMorgenOderDenTag() {
        let jetzt = tag(10, 12)
        XCTAssertEqual(Uebersicht.wann(tag(10, 14, 5), ganztags: false, jetzt: jetzt, kalender: kalender), "Heute, 14:05")
        XCTAssertEqual(Uebersicht.wann(tag(11, 0), ganztags: true, jetzt: jetzt, kalender: kalender), "Morgen, ganztägig")
        let spaeter = Uebersicht.wann(tag(14, 9, 30), ganztags: false, jetzt: jetzt, kalender: kalender)
        XCTAssertTrue(spaeter.contains("14") && spaeter.hasSuffix(", 09:30"), spaeter)
    }

    func testFaelligSagtUeberfaelligHeuteMorgen() {
        let jetzt = tag(10, 12)
        XCTAssertNil(Uebersicht.faellig(nil, jetzt: jetzt, kalender: kalender))
        XCTAssertEqual(Uebersicht.faellig(tag(9, 23), jetzt: jetzt, kalender: kalender), "Überfällig")
        XCTAssertEqual(Uebersicht.faellig(tag(10, 8), jetzt: jetzt, kalender: kalender), "Heute")
        XCTAssertEqual(Uebersicht.faellig(tag(11, 8), jetzt: jetzt, kalender: kalender), "Morgen")
        XCTAssertTrue(Uebersicht.faellig(tag(20, 8), jetzt: jetzt, kalender: kalender)?.contains("20") ?? false)
    }

    func testTitelUndAnzahl() {
        XCTAssertEqual(Uebersicht.titel(nil), "Ohne Titel")
        XCTAssertEqual(Uebersicht.titel("  "), "Ohne Titel")
        XCTAssertEqual(Uebersicht.titel(" Probe "), "Probe")
        XCTAssertEqual(Uebersicht.anzahl(1, eins: "Foto", viele: "Fotos"), "1 Foto")
        XCTAssertEqual(Uebersicht.anzahl(0, eins: "Foto", viele: "Fotos"), "0 Fotos")
        XCTAssertEqual(Uebersicht.anzahl(12_345, eins: "Foto", viele: "Fotos"), "12.345 Fotos")
    }
}

final class HausTests: XCTestCase {
    private func kachel(_ art: HausArt, an: Bool = false, hell: Int? = nil, da: Bool = true, kennung: String = "00aa") -> Kachel {
        Kachel(kennung: kennung, name: "Testlampe", art: art, an: an, helligkeit: hell, erreichbar: da)
    }

    func testTippSchaltetUm() {
        XCTAssertEqual(HausRegeln.tipp(kachel(.licht)), Schaltwunsch(aktion: .an, wert: 0))
        XCTAssertEqual(HausRegeln.tipp(kachel(.licht, an: true, hell: 40)), Schaltwunsch(aktion: .aus, wert: 0))
        XCTAssertEqual(HausRegeln.tipp(kachel(.steckdose, an: true)), Schaltwunsch(aktion: .aus, wert: 0))
        XCTAssertEqual(HausRegeln.tipp(kachel(.szene)), Schaltwunsch(aktion: .ausloesen, wert: 0))
        XCTAssertNil(HausRegeln.tipp(kachel(.licht, da: false)))
    }

    func testNurLampenLassenSichDimmen() {
        XCTAssertEqual(HausRegeln.helligkeit(kachel(.licht), prozent: 30), Schaltwunsch(aktion: .helligkeit, wert: 30))
        XCTAssertEqual(HausRegeln.helligkeit(kachel(.licht), prozent: 250), Schaltwunsch(aktion: .helligkeit, wert: 100))
        XCTAssertEqual(HausRegeln.helligkeit(kachel(.licht), prozent: -5), Schaltwunsch(aktion: .helligkeit, wert: 0))
        XCTAssertNil(HausRegeln.helligkeit(kachel(.steckdose), prozent: 30))
        XCTAssertNil(HausRegeln.helligkeit(kachel(.szene), prozent: 30))
        XCTAssertNil(HausRegeln.helligkeit(kachel(.licht, da: false), prozent: 30))
    }

    func testZustandInEinemWort() {
        XCTAssertEqual(HausRegeln.zustand(kachel(.licht)), "Aus")
        XCTAssertEqual(HausRegeln.zustand(kachel(.licht, an: true)), "An")
        XCTAssertEqual(HausRegeln.zustand(kachel(.licht, an: true, hell: 30)), "30 %")
        XCTAssertEqual(HausRegeln.zustand(kachel(.steckdose, an: true)), "An")
        XCTAssertEqual(HausRegeln.zustand(kachel(.szene)), "Szene")
        XCTAssertEqual(HausRegeln.zustand(kachel(.licht, an: true, da: false)), "Nicht erreichbar")
        XCTAssertEqual(HausRegeln.vorlesen(kachel(.licht, an: true, hell: 30)), "Testlampe, 30 %")
        for art in [HausArt.licht, .steckdose, .szene] {
            XCTAssertFalse(HausRegeln.symbol(kachel(art)).isEmpty)
        }
    }

    func testRaumTeiltSichInSzenenUndGeraete() {
        let raum = Raum(name: "Testraum", geraete: [kachel(.licht, kennung: "a"), kachel(.szene, kennung: "b"), kachel(.steckdose, kennung: "c")])
        XCTAssertEqual(HausRegeln.szenen(raum).map { $0.kennung }, ["b"])
        XCTAssertEqual(HausRegeln.geraete(raum).map { $0.kennung }, ["a", "c"])
        let neu = HausRegeln.ersetzt([raum], durch: kachel(.licht, an: true, hell: 80, kennung: "a"))
        XCTAssertEqual(neu[0].geraete[0].helligkeit, 80)
        XCTAssertEqual(neu[0].geraete[1], raum.geraete[1])
        XCTAssertNotNil(HausRegeln.hinweis("sperre_unklar"))
        XCTAssertNil(HausRegeln.hinweis(""))
    }
}

final class KopplungTests: XCTestCase {
    private let abdruck = String(repeating: "ab", count: 32)
    private let code = String(repeating: "c1", count: 16)

    /// Eine Adresse aus Teilen. Hier steht absichtlich nie eine ganze Adresse im Text: Die Quelltext-Prüfung lässt
    /// keine zu. Alle Werte sind erfunden; nur der Bereich (privates Netz von Tailscale) stimmt.
    private func adr(_ teile: [String] = ["100", "64", "0", "1"], port: String = "8443") -> String {
        teile.joined(separator: ".") + ":" + port
    }

    private func bild(v: Int = 1, a: String? = nil, f: String? = nil, c: String? = nil) -> String {
        "{\"v\":\(v),\"a\":\"\(a ?? adr())\",\"f\":\"\(f ?? abdruck)\",\"c\":\"\(c ?? code)\"}"
    }

    func testGutesBildWirdGelesen() {
        XCTAssertEqual(Koppelbild.lesen(bild()), Koppelbild(adresse: adr(), fingerabdruck: abdruck, code: code))
    }

    /// Fund F1: Die App nimmt nur Adressen aus dem privaten Netz von Tailscale an, als Zahlen. Dieselben Fälle prüft
    /// der Dienst (test_s2_koppeln.py, TailnetAdresse).
    func testNurAdressenAusDemTailnet() {
        for gut in [adr(), adr(["100", "64", "0", "0"], port: "1"), adr(["100", "127", "255", "255"], port: "65535"),
                    adr(["100", "100", "1", "2"], port: "443")] {
            XCTAssertTrue(Koppelbild.istAdresse(gut), gut)
            XCTAssertNotNil(Koppelbild.lesen(bild(a: gut)), gut)
        }
        let schlecht = ["", "rechner.beispiel:8443", "[fd00::1]:443", "[fd7a:115c:a1e0::1]:443", "name@rechner:443", ":443",
                        adr(["100", "63", "255", "255"]), adr(["100", "128", "0", "1"]), adr(["101", "64", "0", "1"]),
                        adr(["10", "0", "0", "1"]), adr(["192", "168", "1", "1"]), adr(["127", "0", "0", "1"]),
                        adr(["8", "8", "8", "8"]), adr().replacingOccurrences(of: ":8443", with: ""), adr(port: "0"),
                        adr(port: "65536"), adr(port: "080"), adr(port: ""), adr(port: "443/x"),
                        adr(["100", "064", "0", "1"]), adr(["100", "64", "0", "256"]), adr(["100", "64", "0"]),
                        adr(["100", "64", "0", "1", "5"]), adr(["100", "64", "", "1"]), adr(["0x64", "64", "0", "1"]),
                        adr(["100", "64", "0", "-1"]), adr(["１００", "64", "0", "1"]), adr(port: "４４３"),
                        "x@" + adr(), adr() + ":1"]
        for text in schlecht {
            XCTAssertFalse(Koppelbild.istAdresse(text), text)
            XCTAssertNil(Koppelbild.lesen(bild(a: text)), text)
            XCTAssertNil(Koppelbild.lesen("nova1/\(text)/\(abdruck)/\(code)"), text)
        }
        // Leerraum gehört nie in eine Adresse. (Nur im kopierten Koppeltext wird er vor dem Lesen entfernt.)
        for text in [" " + adr(), adr() + " ", adr() + "\n", adr(port: "44 3")] {
            XCTAssertFalse(Koppelbild.istAdresse(text), text)
            XCTAssertNil(Koppelbild.lesen(bild(a: text)), text)
        }
    }

    func testAllesAndereIstKeinKoppelbild() {
        let falsch = ["", "kein bild", "{}", "[1]", bild(v: 2), bild(a: "rechner.beispiel"), bild(a: "rechner.beispiel:0"),
                      bild(a: "rechner.beispiel:99999"), bild(a: "name@rechner:443"), bild(a: "rechner.beispiel:443/pfad"),
                      bild(a: "rechner beispiel:443"), bild(a: ":443"), bild(f: "AB" + abdruck.dropFirst(2)), bild(f: "ab"),
                      bild(c: "c1"), bild(c: String(repeating: "zz", count: 16)), bild() + String(repeating: " ", count: 400)]
        for text in falsch {
            XCTAssertNil(Koppelbild.lesen(text), text)
        }
    }

    /// Koppeln ohne Monitor: derselbe Inhalt als einmaliger Text, auch wenn er umbrochen kopiert wurde.
    func testKoppeltextWirdGelesen() {
        let text = "nova1/\(adr())/\(abdruck)/\(code)"
        let erwartet = Koppelbild(adresse: adr(), fingerabdruck: abdruck, code: code)
        XCTAssertEqual(Koppelbild.lesen(text), erwartet)
        let umbrochen = "  nova1/\(adr())/\(abdruck.prefix(20))\n\(abdruck.dropFirst(20))/\(code.prefix(7)) \r\n\(code.dropFirst(7))\n"
        XCTAssertEqual(Koppelbild.lesen(umbrochen), erwartet)
        let falsch = ["nova1/", "nova1/\(adr())/\(abdruck)", text + "/mehr", "nova2/\(adr())/\(abdruck)/\(code)",
                      "NOVA1/\(adr())/\(abdruck)/\(code)", "x" + text, "nova1/\(adr().dropLast(5))/\(abdruck)/\(code)",
                      "nova1/\(adr())/\(abdruck.uppercased())/\(code)", "nova1/\(adr())/\(abdruck)/\(code.dropLast())",
                      "nova1/rechner.beispiel:8443/\(abdruck)/\(code)", "nova1//\(abdruck)/\(code)", text + String(repeating: " ", count: 400)]
        for kaputt in falsch {
            XCTAssertNil(Koppelbild.lesen(kaputt), kaputt)
        }
    }

    /// Nur was nach einem Koppeltext aussieht, lässt die App die Zwischenablage leeren. Fremdes bleibt unberührt.
    func testWasAlsKoppeltextGilt() {
        for text in ["nova1/\(adr())/\(abdruck)/\(code)", "nova1/rechner.beispiel:8443/\(abdruck)/\(code)", "nova1/kaputt", " nova1/\n", "nova1/" + String(repeating: "x", count: 5_000)] {
            XCTAssertTrue(Koppelbild.istKoppeltext(text), String(text.prefix(30)))
        }
        for text in ["", "Einkaufsliste: Milch", bild(), "ein Satz mit nova1/ mittendrin", "Nova1/x"] {
            XCTAssertFalse(Koppelbild.istKoppeltext(text), text)
        }
    }

    /// Die eigene Rechnung des Abdrucks gegen die bekannten Probewerte (auch an den Grenzen der Blöcke).
    func testAbdruckProbewerte() {
        XCTAssertEqual(Hex.text(Sha256.abdruck("")), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(Hex.text(Sha256.abdruck("abc")), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(Hex.text(Sha256.abdruck("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")),
                       "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        let viele = [55: "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
                     56: "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a",
                     63: "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34",
                     64: "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
                     65: "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0",
                     119: "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb",
                     120: "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c",
                     1000: "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"]
        for (laenge, wert) in viele {
            XCTAssertEqual(Hex.text(Sha256.abdruck(String(repeating: "a", count: laenge))), wert, "\(laenge)")
        }
        XCTAssertEqual(Hex.text(Sha256.abdruck("Grüße")), Hex.text(Sha256.abdruck(Array("Grüße".utf8))))
    }

    /// Dieselben festen Werte wie im Test des Dienstes (test_s2_koppeln.py, test_rechnung_feste_werte).
    func testKoppelrechnungFesteWerte() {
        let geraet = "04" + String(repeating: "11", count: 64)
        let freigabe = "04" + String(repeating: "22", count: 64)
        let zufallApp = String(repeating: "33", count: 32)
        let fest = String(repeating: "0123456789abcdef", count: 2)
        XCTAssertEqual(Koppelrechnung.zusage(schluesselGeraet: geraet, schluesselFreigabe: freigabe, zufallApp: zufallApp),
                       "17cb77c7b1817ba7b5c35d17b38f8274a2d1a969f97b517e406e6b51a660662b")
        func zeichen(_ fingerabdruck: String, _ zufallDienst: String, _ schluessel: String) -> String {
            Koppelrechnung.pruefzeichen(code: fest, fingerabdruck: fingerabdruck, schluesselGeraet: schluessel, schluesselFreigabe: freigabe,
                                        zufallApp: zufallApp, zufallDienst: zufallDienst)
        }
        let zufallDienst = String(repeating: "44", count: 32)
        XCTAssertEqual(zeichen(abdruck, zufallDienst, geraet), "435799")
        XCTAssertEqual(zeichen(abdruck, String(repeating: "0", count: 62) + "26", geraet), "005754")      // führende Nullen bleiben
        // Anderer Fingerabdruck (fremder Rechner) oder anderer Schlüssel: andere Ziffern.
        XCTAssertFalse(zeichen(String(repeating: "ef", count: 32), zufallDienst, geraet) == "435799")
        XCTAssertFalse(zeichen(abdruck, zufallDienst, freigabe) == "435799")
    }

    /// Fund F1. Dieselben festen Werte wie im Test des Dienstes (test_s2_koppeln.py, test_feste_werte_fuer_die_app).
    func testFertigwortFesteWerte() {
        let geraet = "04" + String(repeating: "11", count: 64)
        let freigabe = "04" + String(repeating: "22", count: 64)
        let fest = String(repeating: "0123456789abcdef", count: 2)
        func wort(_ fingerabdruck: String, _ zufallDienst: String, _ schluessel: String) -> String {
            Koppelrechnung.fertigwort(code: fest, fingerabdruck: fingerabdruck, schluesselGeraet: schluessel, schluesselFreigabe: freigabe,
                                      zufallApp: String(repeating: "33", count: 32), zufallDienst: zufallDienst)
        }
        XCTAssertEqual(wort(abdruck, String(repeating: "44", count: 32), geraet), "ROWOLI")
        XCTAssertEqual(wort(abdruck, String(repeating: "45", count: 32), geraet), "NORELI")
        // Anderer Fingerabdruck (fremder Rechner) oder anderer Schlüssel: anderes Wort.
        XCTAssertFalse(wort(String(repeating: "ef", count: 32), String(repeating: "44", count: 32), geraet) == "ROWOLI")
        XCTAssertFalse(wort(abdruck, String(repeating: "44", count: 32), freigabe) == "ROWOLI")
    }

    /// Fund F1: Nur das richtige Wort macht aus dem Koppeln eine Verbindung, und nur einmal.
    func testNurDasRichtigeFertigwortGilt() {
        var versuch = Koppelversuch(ziffern: "123456", wort: "ROWOLI")
        XCTAssertEqual(versuch.ziffern, "123456")
        XCTAssertEqual(versuch.pruefen("NORELI"), .nochmal)
        XCTAssertEqual(versuch.falsch, 1)
        for halb in ["", " ", "ROWOL", "ROWOLIX", "R0WOLI", "ROWÖLI", "123456", "ROWOLY"] {   // kein ganzes Wort: zählt nicht
            XCTAssertEqual(versuch.pruefen(halb), .nochmal, halb)
            XCTAssertFalse(Koppelversuch.vollstaendig(halb), halb)
        }
        XCTAssertEqual(versuch.falsch, 1)
        XCTAssertEqual(versuch.pruefen(" ro wo li\n"), .stimmt)                  // groß oder klein, mit Leerzeichen
        XCTAssertEqual(versuch.pruefen("ROWOLI"), .verworfen)                    // ein Versuch gilt nur einmal
        XCTAssertTrue(Koppelversuch.vollstaendig("rowoli"))
        XCTAssertEqual(Koppelversuch.bereinigt(" ro wo\tli "), "ROWOLI")
    }

    func testFuenfFalscheWoerterBeendenDasKoppeln() {
        var versuch = Koppelversuch(ziffern: "123456", wort: "ROWOLI")
        for _ in 1..<Koppelversuch.versuche {
            XCTAssertEqual(versuch.pruefen("NORELI"), .nochmal)
        }
        XCTAssertEqual(versuch.pruefen("NORELI"), .verworfen)
        XCTAssertEqual(versuch.pruefen("ROWOLI"), .verworfen)                    // danach hilft auch das richtige Wort nicht mehr
        var leer = Koppelversuch(ziffern: "123456", wort: "")
        XCTAssertEqual(leer.pruefen(""), .verworfen)                             // ohne gerechnetes Wort gilt nie etwas
    }

    /// Solange das Fertig-Wort fehlt, darf eine Antwort des Servers höchstens das Koppeln beenden, nie verbinden.
    func testServerantwortKannNurBeenden() {
        for grund in [Grund.ok, .wartetAufBestaetigung, .zaehlerAlt, .stoerung, .zuVieleNachrichten] {
            XCTAssertFalse(Koppelversuch.vorbei(grund), grund.rawValue)
        }
        for grund in [Grund.unbekanntesGeraet, .geraetGesperrt, .codeFalsch, .unterschriftFalsch, .formFalsch, .nichtErlaubt] {
            XCTAssertTrue(Koppelversuch.vorbei(grund), grund.rawValue)
        }
    }

    func testZufallDerAppIstJedesMalNeu() {
        let werte = Set((0..<20).map { _ in Koppelrechnung.zufall() })
        XCTAssertEqual(werte.count, 20)
        for wert in werte {
            XCTAssertTrue(Koppelbild.istHex(wert, laenge: 64), wert)
        }
    }

    func testLaufnummerWirdImmerGroesser() {
        let jetzt = Date(timeIntervalSince1970: 2_000_000)
        XCTAssertEqual(Laufnummer.naechste(letzte: 0, jetzt: jetzt), 2_000_000_000)
        XCTAssertEqual(Laufnummer.naechste(letzte: 2_000_000_000, jetzt: jetzt), 2_000_000_001)
        XCTAssertEqual(Laufnummer.naechste(letzte: 9_000_000_000_000, jetzt: jetzt), 9_000_000_000_001)
        XCTAssertTrue(Laufnummer.naechste(letzte: 0, jetzt: Date(timeIntervalSince1970: 4_102_444_800)) < 9_007_199_254_740_992)
    }

    func testPruefzeichenUndSaetze() {
        XCTAssertEqual(Pruefzeichen.lesbar("123456"), "123 456")
        XCTAssertEqual(Pruefzeichen.lesbar("12"), "12")
        for grund in Grund.allCases {
            XCTAssertTrue(grund.satz.count > 8, grund.rawValue)
        }
        XCTAssertEqual(VerbindungsStand.abgelehnt(.geraetGesperrt).satz, Grund.geraetGesperrt.satz)
        XCTAssertFalse(VerbindungsStand.nichtErreichbar.satz.isEmpty)
        XCTAssertFalse(VerbindungsStand.wartetAufBestaetigung("123456").satz.contains("123456"))
    }

    func testHexInKleinbuchstaben() {
        XCTAssertEqual(Hex.text([0, 1, 171, 255] as [UInt8]), "0001abff")
        XCTAssertEqual(Hex.text(Data([4, 16])), "0410")
        XCTAssertEqual(Hex.text([UInt8]()), "")
    }

    func testKopplungLaesstSichMerken() {
        let alt = Kopplung(adresse: adr(), fingerabdruck: abdruck, geraet: "00ff", bestaetigt: true, laufnummer: 7)
        let neu = try? JSONDecoder().decode(Kopplung.self, from: JSONEncoder().encode(alt))
        XCTAssertEqual(neu, alt)
    }
}

final class VertragFormTests: XCTestCase {
    private func lesen<T: Decodable>(_ typ: T.Type, _ text: String) -> T? {
        try? JSONDecoder().decode(AntwortDaten<T>.self, from: Data(text.utf8)).daten
    }

    func testKoerperHatGenauDieFelderDesVertrags() {
        let koerper = Koerper(v: Vertrag.version, art: .hausSchalten, geraet: "00ff", zaehler: 5, schluessel: .geraet,
                              inhalt: HausSchalten(kennung: "0123456789abcdef", aktion: .helligkeit, wert: 30))
        let daten = (try? JSONEncoder().encode(koerper)) ?? Data()
        let gelesen = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any] ?? [:]
        XCTAssertEqual(Set(gelesen.keys), ["v", "art", "geraet", "zaehler", "schluessel", "inhalt"])
        XCTAssertEqual(gelesen["art"] as? String, "haus_schalten")
        XCTAssertEqual(gelesen["v"] as? Int, 2)
        let inhalt = gelesen["inhalt"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(inhalt.keys), ["kennung", "aktion", "wert"])
        XCTAssertEqual(inhalt["aktion"] as? String, "helligkeit")
        let leer = (try? JSONEncoder().encode(Koerper(v: 2, art: .hausHolen, geraet: "", zaehler: 1, schluessel: .geraet, inhalt: Leer()))) ?? Data()
        XCTAssertTrue(String(decoding: leer, as: UTF8.self).contains("\"inhalt\":{}"))
    }

    func testAntwortenDesDienstesWerdenGelesen() {
        let kopf = try? JSONDecoder().decode(AntwortKopf.self, from: Data("{\"ok\":false,\"grund\":\"zaehler_alt\",\"daten\":{}}".utf8))
        XCTAssertEqual(kopf?.grund, .zaehlerAlt)
        XCTAssertNil(try? JSONDecoder().decode(AntwortKopf.self, from: Data("{\"ok\":false,\"grund\":\"frei erfunden\",\"daten\":{}}".utf8)))
        let chat = lesen(ChatAntwort.self, """
            {"daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"a","zeit":5},"antwort":{"nr":2,"wer":"nova","text":"b","zeit":6},
            "vorschlag":{"nummer":"00","text":"Testlampe an","pruefwert":"11","laeuft_ab_in":120},"ausgefuehrt":false}}
            """)
        XCTAssertEqual(chat?.vorschlag?.text, "Testlampe an")
        XCTAssertEqual(chat?.antwort.nr, 2)
        let ohne = lesen(ChatAntwort.self, """
            {"daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"a","zeit":5},"antwort":{"nr":2,"wer":"nova","text":"b","zeit":6},
            "vorschlag":null,"ausgefuehrt":true}}
            """)
        XCTAssertNil(ohne?.vorschlag)
        XCTAssertEqual(ohne?.ausgefuehrt, true)
        let haus = lesen(HausStand.self, """
            {"daten":{"raeume":[{"name":"Testraum","geraete":[{"kennung":"00aa","name":"Testlampe","art":"licht","an":true,
            "helligkeit":null,"erreichbar":true}]}],"hinweis":"","lampen_ohne_nachfrage":false}}
            """)
        XCTAssertEqual(haus?.raeume.first?.geraete.first?.art, .licht)
        XCTAssertNil(haus?.raeume.first?.geraete.first?.helligkeit)
        let fragen = lesen(Fragen.self, """
            {"daten":{"fragen":[{"kennung":"probe-1","text":"Testfrage?","empfehlung":"Ja.","stufe":"face_id","pruefwert":"22","laeuft_ab_in":0}]}}
            """)
        XCTAssertEqual(fragen?.fragen.first?.stufe, .faceId)
        XCTAssertNil(lesen(HausStand.self, "{\"daten\":{\"raeume\":[{\"name\":\"x\",\"geraete\":[{\"kennung\":\"a\",\"name\":\"b\",\"art\":\"tuer\",\"an\":true,\"helligkeit\":null,\"erreichbar\":true}]}],\"hinweis\":\"\",\"lampen_ohne_nachfrage\":false}}"))
    }
}
