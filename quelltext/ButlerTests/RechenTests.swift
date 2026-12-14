// Tests der Rechenteile (Auftrag 023): Menü, Gespräch, Gruß, Erlaubnis-Texte, Dashboard-Regeln.
// Diese Datei braucht kein iPhone: Sie läuft auch am Mini-PC (tests/app023/pruefen.sh) und in der Bauumgebung.
// Alle Werte sind erfundene Testwerte.
import Foundation
import XCTest
@testable import Butler

final class MenueTests: XCTestCase {
    func testMenueHatVierBereicheInReihenfolge() {
        XCTAssertEqual(Bereich.allCases.map { $0.titel }, ["Meine Projekte", "Dashboard", "Haussteuerung", "Einstellungen"])
    }

    func testNurProjekteUndHausOhneVerbindung() {
        XCTAssertNotNil(Bereich.projekte.nochNichtVerbunden)
        XCTAssertNotNil(Bereich.haus.nochNichtVerbunden)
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
    func testLeeresWirdNichtAufgenommen() {
        var gespraech = Gespraech()
        XCTAssertFalse(gespraech.aufnehmen(""))
        XCTAssertFalse(gespraech.aufnehmen("  \n\t "))
        XCTAssertTrue(gespraech.beitraege.isEmpty)
    }

    func testTextWirdBereinigtUndGezaehlt() {
        var gespraech = Gespraech()
        XCTAssertTrue(gespraech.aufnehmen("  Testsatz eins \n"))
        XCTAssertTrue(gespraech.aufnehmen("Testsatz zwei"))
        XCTAssertEqual(gespraech.beitraege.map { $0.text }, ["Testsatz eins", "Testsatz zwei"])
        XCTAssertEqual(gespraech.beitraege.map { $0.id }, [1, 2])
    }

    func testUeberlangerTextWirdGekuerzt() {
        var gespraech = Gespraech()
        XCTAssertTrue(gespraech.aufnehmen(String(repeating: "a", count: Gespraech.hoechstlaenge + 50)))
        XCTAssertEqual(gespraech.beitraege.first?.text.count, Gespraech.hoechstlaenge)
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
    func testEsSindGenauSechsErlaubnisse() {
        XCTAssertEqual(ErlaubnisArt.allCases.map { $0.rawValue },
                       ["kalender", "erinnerungen", "kontakte", "fotos", "mikrofon", "sprache"])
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
        XCTAssertEqual(Set(ErlaubnisArt.allCases.map { $0.infoSchluessel }).count, 6)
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
