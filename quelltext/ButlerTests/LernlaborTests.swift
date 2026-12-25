import XCTest
@testable import Butler

final class LernlaborTests: XCTestCase {
    private func lauf(_ werte: [Double], profil: Lernlabor.Profil = .mutig) -> [Lernlabor.Schritt] {
        let daten = werte.enumerated().map { Lernlabor.Messung(datum: String($0.offset), wert: $0.element) }
        return Lernlabor.simulieren(daten, profil: profil)
    }

    private func quelle(_ punkte: [String], _ werte: [Double]) throws -> [Lernlabor.Messung]? {
        let jetzt = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-21T18:00:00Z"))
        let daten: [String: Any] = [
            "berechnet": "21.12.2026", "von": "16.12.2026", "bis": punkte.last ?? "",
            "punkte": punkte, "trades": [],
            "ansaetze": [["name": "Halten", "kurve": werte, "ende": werte.last ?? 0,
                          "rendite": 0.0, "rueckgang": 0.0]]
        ]
        let labor = try JSONDecoder().decode(StandGesamt.Labor.self, from: JSONSerialization.data(withJSONObject: daten))
        return Lernlabor.messungen(labor, jetzt: jetzt)
    }

    func testLernlaborOhneVorabendUndOffenenUTCTag() throws {
        let tage = [16, 17, 18, 19, 20, 21].map { "\($0).12.2026" }
        let werte = [200.0, 199, 205, 198, 180, 191]
        XCTAssertEqual(try quelle(tage, werte)?.map(\.wert), [199, 205, 198, 180])
        XCTAssertNil(try quelle(tage, Array(werte.dropLast())))
        var doppelt = tage
        doppelt[3] = tage[2]
        XCTAssertNil(try quelle(doppelt, werte))
        var ungeordnet = tage
        ungeordnet.swapAt(2, 3)
        XCTAssertNil(try quelle(ungeordnet, werte))
        XCTAssertNil(try quelle(tage + ["22.12.2026"], werte + [200]))
    }

    func testLernlaborVerwirftDefekteUndZuKurzeReihen() {
        XCTAssertTrue(lauf([100, 105, 108]).isEmpty)
        for wert in [0.0, -1, .nan, .infinity] {
            XCTAssertTrue(lauf([100, 105, wert, 110]).isEmpty)
        }
    }

    func testLernlaborKauftMitDerGewaehltenNettoquote() throws {
        for profil in Lernlabor.Profil.allCases {
            let anfang = try XCTUnwrap(lauf([98, 99, 100, 110], profil: profil).first)
            let netto = 200 / (1 + profil.anteil * 0.002)
            XCTAssertEqual(anfang.anteil, profil.anteil)
            XCTAssertEqual(anfang.lernbot.kosten, 200 - netto, accuracy: 1e-8)
            XCTAssertEqual(anfang.lernbot.stand, netto * (1 + profil.anteil * 0.1), accuracy: 1e-8)
            XCTAssertEqual(anfang.lernbot, anfang.vergleich)
        }
    }

    func testLernlaborKeineKostenOhneEinsatz() throws {
        let ende = try XCTUnwrap(lauf([100, 100, 100, 100, 100, 100]).last)
        XCTAssertEqual(ende.lernbot.kosten, 0)
        XCTAssertEqual(ende.lernbot.stand, 200)
        XCTAssertLessThan(ende.vergleich.stand, 200)
        XCTAssertEqual(ende.vergleich.stand + ende.vergleich.kosten, 200, accuracy: 1e-8)
    }

    func testLernlaborWechseltErstNachAuswertungUndAusfuehrungsfrist() {
        // Das erste Intervall kostet Trend Geld. Das zweite war schon geplant.
        let schritte = lauf([98, 99, 100, 95, 97, 98])
        XCTAssertEqual(schritte.map(\.regel), [.trend, .trend, .gegenbewegung])
        XCTAssertEqual(schritte.map(\.anteil), [0.9, 0.9, 0.9])
    }

    func testLernlaborKeineKenntnisSpaetererWerte() throws {
        let anfang = [110.0, 105, 100, 105, 108, 107]
        let normal = lauf(anfang)
        let danach = lauf(anfang + [2, 2000, 2000])
        XCTAssertEqual(normal, Array(danach.prefix(normal.count)))
        let abweichend = lauf([110, 105, 100, 105, 80, 107])
        let a = try XCTUnwrap(normal.last)
        let b = try XCTUnwrap(abweichend.last)
        XCTAssertEqual(a.regel, b.regel)
        XCTAssertEqual(a.anteil, b.anteil)
    }

    func testLernlaborBremseVerkauftUndBleibtInBar() throws {
        let schritte = lauf([98, 99, 100, 70, 180, 200])
        let eins = try XCTUnwrap(schritte.first)
        let ende = try XCTUnwrap(schritte.last)
        XCTAssertTrue(eins.lernbot.gestoppt)
        XCTAssertGreaterThan(eins.lernbot.rueckgang, 0.15)
        let position = 200 * 0.9 / (1 + 0.9 * 0.002)
        XCTAssertEqual(eins.lernbot.kosten, 0.002 * position * 1.7, accuracy: 1e-8)
        XCTAssertEqual(eins.lernbot, ende.lernbot)
        XCTAssertEqual(ende.regel, .stopp)
        XCTAssertEqual(ende.anteil, 0)
    }
}
