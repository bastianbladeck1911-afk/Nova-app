import XCTest
@testable import Butler

final class LernlaborTests: XCTestCase {
    private func lauf(_ werte: [Double], profil: Lernlabor.Profil = .mutig) -> [Lernlabor.Schritt] {
        let daten = werte.enumerated().map { Lernlabor.Messung(datum: String($0.offset), wert: $0.element) }
        return Lernlabor.simulieren(daten, profil: profil)
    }

    // Die Testantwort hat dieselben JSON-Typen wie der Dienst. Insbesondere keine
    // implizite Konvertierung heterogener Swift-Container über [String: Any].
    private struct Testantwort: Encodable {
        struct Ansatz: Encodable {
            let name = "Halten"
            let kurve: [Double]
            let ende: Double
            let rendite = 0.0
            let rueckgang = 0.0
        }

        let berechnet = "21.12.2026"
        let von = "16.12.2026"
        let bis: String
        let punkte: [String]
        let trades: [String] = []
        let ansaetze: [Ansatz]
    }

    private func quelle(_ punkte: [String], _ werte: [Double]) throws -> [Lernlabor.Messung]? {
        // 21.12.2026, 18 Uhr UTC. Die Zeitzone des Simulators hat keinen Einfluss.
        let jetzt = Date(timeIntervalSince1970: 1_797_876_000)
        let halten = Testantwort.Ansatz(kurve: werte, ende: werte.last ?? 0)
        let daten = Testantwort(bis: punkte.last ?? "", punkte: punkte, ansaetze: [halten])
        let roh = try JSONEncoder().encode(daten)
        let labor = try JSONDecoder().decode(StandGesamt.Labor.self, from: roh)
        XCTAssertEqual(labor.punkte, punkte)
        XCTAssertEqual(labor.ansaetze.first?.kurve, werte)
        return Lernlabor.messungen(labor, jetzt: jetzt)
    }

    func testLernlaborOhneVorabendUndOffenenUTCTag() throws {
        let tage = ["16.12.2026", "17.12.2026", "18.12.2026", "19.12.2026", "20.12.2026", "21.12.2026"]
        let werte: [Double] = [200, 199, 205, 198, 180, 191]
        let abgeschlossen = try quelle(tage, werte)
        XCTAssertEqual(abgeschlossen?.map(\.wert), [199, 205, 198, 180])
        XCTAssertEqual(abgeschlossen?.map(\.datum), Array(tage[1...4]))

        let unvollstaendig = try quelle(tage, Array(werte.dropLast()))
        XCTAssertNil(unvollstaendig)
        var doppelt = tage
        doppelt[3] = tage[2]
        let wiederholt = try quelle(doppelt, werte)
        XCTAssertNil(wiederholt)
        var ungeordnet = tage
        ungeordnet.swapAt(2, 3)
        let vertauscht = try quelle(ungeordnet, werte)
        XCTAssertNil(vertauscht)
        let zukunft = try quelle(tage + ["22.12.2026"], werte + [200])
        XCTAssertNil(zukunft)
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
