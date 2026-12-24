import XCTest
@testable import Butler

final class HausSchutzTests: XCTestCase {
    private func testpunkt(_ art: HausArt) -> Kachel {
        Kachel(kennung: "probe", name: "Test", art: art, an: false, helligkeit: nil, erreichbar: true)
    }
    func testNurLichtUndGepruefteSzenen() throws {
        let tag = Date(timeIntervalSince1970: 86400 + 12 * 3600)
        let nacht = Date(timeIntervalSince1970: 86400)
        let an = Schaltwunsch(aktion: .an, wert: 0)
        let szene = Schaltwunsch(aktion: .ausloesen, wert: 0)
        XCTAssertTrue(HausRegeln.freigegeben(testpunkt(.licht), an, zur: tag))
        XCTAssertTrue(HausRegeln.freigegeben(testpunkt(.szene), szene, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.steckdose), an, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.licht), szene, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.szene), an, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.licht), an, zur: nacht))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.szene), szene, zur: nacht))
    }

    private func licht(_ name: String, an: Bool = false, da: Bool = true) -> Kachel {
        Kachel(kennung: name, name: name, art: .licht, an: an, helligkeit: nil, erreichbar: da)
    }

    func testReihenfolgeUndGenauerRaumname() {
        XCTAssertEqual(LichtRaum.allCases.map(\.rawValue), ["Wohnzimmer", "Esszimmer", "Küche", "Schlafzimmer"])
        XCTAssertEqual(["Wohnen", "Essen", "Küche", "Schlafen"].compactMap { LichtRaum(name: $0) }, LichtRaum.allCases)
        for raum in LichtRaum.allCases { XCTAssertEqual(LichtRaum(name: raum.rawValue), raum) }
        XCTAssertNil(LichtRaum(name: "Wohnzimmer daneben"))
        XCTAssertNil(LichtRaum(name: "Flur"))
    }

    func testNurLampenImGewaehltenRaumUndGemischterStand() throws {
        for ziel in LichtRaum.allCases {
            let links = licht("links", an: true)
            let rechts = licht("rechts")
            let raum = Raum(name: ziel.rawValue, geraete: [links, rechts, testpunkt(.szene),
                Kachel(kennung: "Dose", name: "Dose", art: .steckdose, an: true, helligkeit: nil, erreichbar: true)])
            let haus = [raum, Raum(name: "Flur", geraete: [licht("fremd", an: true)])]
            let tipp = try XCTUnwrap(RaumSchaltung(ziel, in: haus))
            XCTAssertEqual(tipp.ziele, [links])
            XCTAssertEqual(tipp.wunsch.aktion, .aus)
            XCTAssertEqual(HausRegeln.raumstand(raum), "1 von 2 an")
            let an = try XCTUnwrap(RaumSchaltung(ziel, in: haus, einschalten: true))
            XCTAssertEqual(an.ziele, [rechts])
            XCTAssertEqual(an.wunsch.aktion, .an)
            XCTAssertFalse(an.bestaetigt(links, fuer: rechts))
            XCTAssertFalse(an.bestaetigt(licht("rechts", an: true, da: false), fuer: rechts))
        }
    }

    func testLeereGesperrteUndMehrdeutigeRaeume() {
        let a = licht("a")
        let b = licht("b", da: false)
        for liste in [[], [testpunkt(.szene)], [testpunkt(.steckdose)], [a, b], [a, a]] {
            let r = Raum(name: "Essen", geraete: liste)
            XCTAssertNil(RaumSchaltung(.essen, in: [r]))
            XCTAssertNil(RaumSchaltung(.essen, in: [r], einschalten: true))
        }
        let r = Raum(name: "Essen", geraete: [a])
        XCTAssertNil(RaumSchaltung(.essen, in: [r, Raum(name: "Küche", geraete: [a])]))
        XCTAssertNil(RaumSchaltung(.essen, in: [r, Raum(name: "Esszimmer", geraete: [licht("c")])]))
        XCTAssertNil(RaumSchaltung(.schlafen, in: [r]))
        XCTAssertEqual(HausRegeln.raumstand(Raum(name: "Essen", geraete: [a, b])), "1 nicht erreichbar")
        XCTAssertEqual(HausRegeln.raumstand(r), "Aus")
    }

    func testZeitgrenzenUndKeineUnnoetigenAuftraege() {
        let jetzt = Date()
        XCTAssertFalse(HausRegeln.aktuell(nil, jetzt: jetzt))
        XCTAssertFalse(HausRegeln.aktuell(jetzt.addingTimeInterval(-91), jetzt: jetzt))
        XCTAssertFalse(HausRegeln.aktuell(jetzt.addingTimeInterval(1), jetzt: jetzt))
        XCTAssertTrue(HausRegeln.aktuell(jetzt.addingTimeInterval(-90), jetzt: jetzt))
        for an in [true, false] {
            let r = Raum(name: "Schlafen", geraete: [licht("a", an: an), licht("b", an: an)])
            XCTAssertEqual(HausRegeln.raumstand(r), an ? "Alle an" : "Alle aus")
            XCTAssertNil(RaumSchaltung(.schlafen, in: [r], einschalten: an))
            XCTAssertEqual(RaumSchaltung(.schlafen, in: [r])?.einschalten, !an)
        }
    }
}
