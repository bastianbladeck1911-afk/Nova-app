import XCTest
@testable import Butler

final class FestpostenTests: XCTestCase {
    private func position(_ menge: String, _ jahr: String = "2026") -> Festposten {
        Festposten(fest: "Sommerfest", jahr: jahr, artikel: "Stoff blau", einheit: "m", menge: menge)
    }

    private func abgeschlossen(_ wert: Festposten) -> Tagesaufgabe {
        var a = Tagesaufgabe(titel: "Listenposten", projektwahl: .jugendclub)
        a.festposten = wert
        a.abschliessen(am: Date(timeIntervalSince1970: 1_800_000_000))
        return a
    }

    func testFestMengePruefenUndSpeichern() throws {
        for menge in ["1", " 12,5 ", "0.05", "10.80", "0,01"] {
            XCTAssertTrue(position(menge).gueltig, menge)
        }
        for menge in ["", "0", "0.00", "1.000", "1,23,4", "-", "-1", "2e8", "4 m", "1,", "1000000000"] {
            XCTAssertFalse(position(menge).gueltig, menge)
        }
        XCTAssertFalse(position("2", "26").gueltig)
        var leer = position("2")
        leer.einheit = " "
        XCTAssertFalse(leer.gueltig)
        let plan = Tagesplan(punkte: [abgeschlossen(position("2,1"))])
        XCTAssertEqual(try JSONDecoder().decode(Tagesplan.self, from: JSONEncoder().encode(plan)), plan)
    }

    func testFestFrueheresJahrOhneMengenErfinden() {
        let plan = Tagesplan(punkte: [abgeschlossen(position("10", "2021")),
                                      abgeschlossen(position("13,95", "2024")),
                                      abgeschlossen(position("97", "2026")),
                                      abgeschlossen(position("42", "2027"))])
        XCTAssertEqual(position("").wertVergleich(in: plan), "2024 · 13,95 m")
        XCTAssertEqual(position("14").wertVergleich(in: plan), "2024 · 13,95 m · 0,05 m mehr")
        XCTAssertEqual(position("13,95").wertVergleich(in: plan), "2024 · 13,95 m · gleiche Menge")
        XCTAssertEqual(position("12.45").wertVergleich(in: plan), "2024 · 13,95 m · 1,5 m weniger")
        XCTAssertNil(position("3", "2021").wertVergleich(in: plan))
    }

    func testFestTrenntEinheitenFesteArtikelUndProjekte() {
        let vorher = position("10", "2025")
        var kisten = vorher
        kisten.einheit = "Kisten"
        var anderesFest = vorher
        anderesFest.fest = "Winterfest"
        var andereWare = vorher
        andereWare.artikel = "Stoff gelb"
        var privat = abgeschlossen(vorher)
        privat.projektwahl = .privat
        var offen = abgeschlossen(vorher)
        offen.fertig = false
        var archiv = abgeschlossen(vorher)
        archiv.abgelegt = true
        let plan = Tagesplan(punkte: [abgeschlossen(kisten), abgeschlossen(anderesFest),
                                      abgeschlossen(andereWare), privat, offen, archiv])
        XCTAssertNil(position("20").wertVergleich(in: plan))
    }

    func testFestAddiertNurLetztePassendePosten() {
        var alt = position("0,1", "2025")
        alt.fest = "  SOMMERFEST "
        alt.artikel = "Stoff   Blau"
        let a = abgeschlossen(alt)
        let b = abgeschlossen(position("0.20", "2025"))
        let c = abgeschlossen(position("99", "2023"))
        let plan = Tagesplan(punkte: [c, a, b])
        XCTAssertEqual(position("0,3").wertVergleich(in: plan), "2025 · 0,3 m aus 2 Posten · gleiche Menge")
        XCTAssertEqual(position("0,2").wertVergleich(in: plan, ohne: a.id), "2025 · 0,2 m · gleiche Menge")
    }
}
