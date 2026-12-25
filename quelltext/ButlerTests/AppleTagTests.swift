import XCTest
@testable import Butler

final class AppleTagTests: XCTestCase {
    private var kalender: Calendar {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return k
    }

    private func zeit(_ tag: Int, _ stunde: Int) -> Date {
        // Der 28. März 2027 hat in Berlin 23 Stunden.
        kalender.date(from: DateComponents(year: 2027, month: 3, day: tag, hour: stunde))!
    }

    func testAppleTagSortiertOhneDatumUndUeberfaelligGetrennt() {
        let liste = [
            Aufgabe(id: "1", titel: "Idee", faellig: nil),
            Aufgabe(id: "2", titel: "Heute", faellig: zeit(28, 0)),
            Aufgabe(id: "3", titel: "Gestern", faellig: zeit(27, 16), mitUhrzeit: true),
            Aufgabe(id: "4", titel: "Morgen", faellig: zeit(29, 0)),
            Aufgabe(id: "5", titel: "Mitternacht", faellig: zeit(28, 0), mitUhrzeit: true)
        ]
        let tag = AppleTag(erinnerungen: liste, jetzt: zeit(28, 10), kalender: kalender)
        XCTAssertEqual(tag.eingang.map(\.titel), ["Idee"])
        XCTAssertEqual(tag.heute.map(\.titel), ["Gestern", "Heute", "Mitternacht"])
        XCTAssertEqual(tag.heute.first?.wann, "Überfällig")
        XCTAssertEqual(tag.heute.first { $0.titel == "Heute" }?.wann, "Heute")
        XCTAssertTrue(tag.heute.last?.wann.contains("00:00") == true)
        XCTAssertEqual(tag.spaeter.map(\.wann), ["Morgen"])
    }

    func testAppleTagTerminEndeUndTageswechsel() {
        let termine = [
            Termin(id: "1", titel: "Vorbei", beginn: zeit(28, 8), ganztags: false, ende: zeit(28, 10)),
            Termin(id: "2", titel: "Läuft", beginn: zeit(27, 19), ganztags: false, ende: zeit(28, 11)),
            Termin(id: "3", titel: "Später", beginn: zeit(29, 0), ganztags: false, ende: zeit(29, 1))
        ]
        let tag = AppleTag(termine: termine, jetzt: zeit(28, 10), kalender: kalender)
        XCTAssertEqual(tag.heute.map(\.wann), ["Jetzt"])
        XCTAssertEqual(tag.vorschau.map(\.titel), ["Läuft"])
        XCTAssertEqual(tag.spaeter.map(\.titel), ["Später"])
        let danach = AppleTag(termine: termine, jetzt: zeit(28, 11), kalender: kalender)
        XCTAssertTrue(danach.heute.isEmpty)
        XCTAssertEqual(danach.vorschau.map(\.titel), ["Später"])
    }

    func testAppleTagVorschauBleibtKurzUndZeigtDieNaechstenUhrzeiten() {
        let ganztags = Termin(id: "1", titel: "Feiertag", beginn: zeit(28, 0), ganztags: true)
        let termin = Termin(id: "2", titel: "Training", beginn: zeit(28, 17), ganztags: false)
        let offen = (1...8).map { Aufgabe(id: "Alt\($0)", titel: "Alt", faellig: zeit(27, $0)) }
        let bald = Aufgabe(id: "2", titel: "Tasche packen", faellig: zeit(28, 16), mitUhrzeit: true)
        let tag = AppleTag(termine: [ganztags, ganztags, termin], erinnerungen: offen + [bald, bald],
                           jetzt: zeit(28, 10), kalender: kalender)
        XCTAssertEqual(tag.heute.count, 11)
        XCTAssertEqual(Set(tag.heute.map(\.id)).count, 11)
        XCTAssertEqual(tag.vorschau.map(\.titel), ["Tasche packen", "Training"])
        XCTAssertEqual(tag.vorschau.map(\.art), [.erinnerung, .termin])
    }

    func testAppleTagOhneFristErzeugtKeinenTermin() {
        let tage = [27, 28, 29]
        for tag in tage {
            let zeile = Aufgabe(id: "a", titel: "Noch offen", faellig: nil)
            let plan = AppleTag(erinnerungen: [zeile], jetzt: zeit(tag, 12), kalender: kalender)
            XCTAssertTrue(plan.vorschau.isEmpty && plan.heute.isEmpty && plan.spaeter.isEmpty)
            XCTAssertEqual(plan.eingang.map(\.wann), ["Ohne Datum"])
        }
    }

    func testEinwurfUnabhaengigVonChatUndAltemEntwurf() throws {
        var alt = Schreibstand(chat: "", gedanken: "", karte: Entwurf())
        let ohneEinwurf = try JSONDecoder().decode(Schreibstand.self, from: JSONEncoder().encode(alt))
        XCTAssertNil(ohneEinwurf.einwurf)
        XCTAssertTrue(ohneEinwurf.leer)
        alt.einwurf = "Molton bestellen"
        XCTAssertFalse(alt.leer)
        let kopie = try JSONDecoder().decode(Schreibstand.self, from: JSONEncoder().encode(alt))
        XCTAssertEqual(kopie.einwurf, alt.einwurf)
        XCTAssertTrue(kopie.chat.isEmpty && kopie.gedanken.isEmpty)
        var plan = Tagesplan()
        XCTAssertTrue(plan.merken(Tagesaufgabe(titel: try XCTUnwrap(kopie.einwurf))))
        let tag = Tagesauswahl(plan, jetzt: zeit(28, 10), kalender: kalender)
        XCTAssertEqual(tag.eingang.map(\.projekt), [.jugendclub])
        XCTAssertNil(tag.fokus)
    }
}
