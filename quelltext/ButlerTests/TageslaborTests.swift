import XCTest
@testable import Butler

final class TageslaborTests: XCTestCase {
    func testEroeffnungsstandIstNichtTagEins() {
        let punkte = ["16.12.2026", "17.12.2026"]
        XCTAssertEqual(LaborRechnung.versuchstag(von: punkte[0], bis: punkte[1], punkte: punkte), 1)
        XCTAssertEqual(LaborRechnung.versuchstag(von: punkte[0], bis: "01.01.2027", punkte: punkte + ["01.01.2027"]), 16)
        XCTAssertNil(LaborRechnung.versuchstag(von: "01.01.2025", bis: punkte[1], punkte: punkte))
    }

    func testVerlustUndGewinnSeitNeustart() {
        XCTAssertEqual(LaborRechnung.unterschied(200), "Unverändert seit Tag 1")
        XCTAssertEqual(LaborRechnung.unterschied(193.12), "−6,88 € seit Tag 1")
        XCTAssertEqual(LaborRechnung.unterschied(211.8), "+11,80 € seit Tag 1")
    }

    func testFehlendeTageUndGekuerzteKurveAuseinanderhalten() {
        XCTAssertNil(LaborRechnung.zeitreihe(tag: 1, anzahl: 2))
        XCTAssertNil(LaborRechnung.zeitreihe(tag: 39, anzahl: 40))
        XCTAssertTrue(LaborRechnung.zeitreihe(tag: 4, anzahl: 4)?.hasPrefix("Es fehlen") == true)
        XCTAssertTrue(LaborRechnung.zeitreihe(tag: 55, anzahl: 40)?.contains("ausgewählte Tage") == true)
    }

    func testNurBotsHabenLernsatz() {
        for name in ["Trend", "Momentum"] {
            XCTAssertEqual(LaborRechnung.gelernt(name)?.filter { $0 == "." }.count, 1)
        }
        XCTAssertNil(LaborRechnung.gelernt("Halten"))
        XCTAssertNil(LaborRechnung.gelernt("Nichtstun"))
    }

    func testEntscheidungNurBeiFrischemBeleg() throws {
        let jetzt = ISO8601DateFormatter().date(from: "2026-12-17T00:16:00Z")!
        let sek = Int(jetzt.timeIntervalSince1970)
        let trend: [String: Any] = ["name": "Trend", "positionen": 0, "kaeufe": 0, "verkaeufe": 0, "gesperrt": 0]
        let momentum: [String: Any] = ["name": "Momentum", "positionen": 0, "kaeufe": 0, "verkaeufe": 0, "gesperrt": 0]
        var p: [String: Any] = ["beschlossen": sek-60, "kursdatum": "16.12.2026", "fuer": "18.12.2026",
                                "bots": [trend, momentum], "naechste_pruefung": sek+3600]
        var daten: [String: Any] = ["berechnet": "17.12.2026", "von": "16.12.2026", "bis": "17.12.2026",
                                     "punkte": ["16.12.2026", "17.12.2026"],
                                     "ansaetze": [["name": "Trend", "kurve": [200.0,200.0], "ende": 200.0, "rendite": 0.0, "rueckgang": 0.0]],
                                     "trades": [], "tagespruefung": p]
        func labor() throws -> StandGesamt.Labor {
            try JSONDecoder().decode(StandGesamt.Labor.self, from: JSONSerialization.data(withJSONObject: daten))
        }
        let frisch = try labor()
        let pruefung = try XCTUnwrap(LaborRechnung.aktuellePruefung(frisch, bestaetigt: true, jetzt: jetzt))
        XCTAssertTrue(LaborRechnung.entscheidung(pruefung, bot: "Trend")?.contains("kein Kaufsignal") == true)
        XCTAssertNotNil(LaborRechnung.naechstePruefung(pruefung, jetzt: jetzt))
        XCTAssertNil(LaborRechnung.naechstePruefung(pruefung, jetzt: jetzt.addingTimeInterval(3601)))
        XCTAssertNil(LaborRechnung.aktuellePruefung(frisch, bestaetigt: false, jetzt: jetzt))
        XCTAssertNil(LaborRechnung.aktuellePruefung(frisch, bestaetigt: true, jetzt: jetzt.addingTimeInterval(86400)))
        var kauf = trend
        kauf["kaeufe"] = 2
        p["bots"] = [kauf, momentum]
        daten["tagespruefung"] = p
        let kaufstand = try labor()
        XCTAssertEqual(kaufstand.ansaetze[0].ende, 200)
        let geplant = try XCTUnwrap(LaborRechnung.aktuellePruefung(kaufstand, bestaetigt: true, jetzt: jetzt))
        XCTAssertTrue(LaborRechnung.entscheidung(geplant, bot: "Trend")?.contains("Wechsel eingeplant") == true)
        daten["tagespruefung"] = "kaputt"
        let alt = try labor()
        XCTAssertEqual(alt.ansaetze[0].ende, 200)
        XCTAssertNil(alt.tagespruefung)
        XCTAssertTrue(LaborRechnung.laufstatus(alt, bestaetigt: true, jetzt: jetzt).contains("nicht übermittelt"))
    }
}
