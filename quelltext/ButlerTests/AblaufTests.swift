import XCTest
@testable import Butler

#if APP_TESTS && targetEnvironment(simulator)
private final class TestLeitung: Verbindung {
    var antworten: [String?] = []
    private(set) var nachrichten: [Nachricht] = []

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        nachrichten.append(nachricht)
        guard !antworten.isEmpty, let text = antworten.removeFirst() else {
            throw URLError(.notConnectedToInternet)
        }
        return Data(text.utf8)
    }
}

final class AblaufTests: XCTestCase {
    let verlauf = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
    let fragen = #"{"ok":true,"grund":"ok","daten":{"fragen":[]}}"#
    let alt = #"{"ok":false,"grund":"zaehler_alt"}"#

    @MainActor
    func testAusfallUndWiederverbindung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, verlauf, fragen]
        await app.auffrischen()
        XCTAssertEqual(app.stand, .nichtErreichbar)
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 1)
        await app.auffrischen()
        XCTAssertEqual(app.stand, .verbunden)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 3)
    }

    @MainActor
    func testVeralteteAnfrageNurEinmalWiederholen() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [alt, alt, verlauf]
        await app.auffrischen()
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(leitung.nachrichten.count, 2)
    }

    @MainActor
    func testGesperrtUndFehlerhafteAntwort() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = ["{", #"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await app.auffrischen()
        XCTAssertNotNil(app.meldung)
        await app.auffrischen()
        XCTAssertEqual(app.stand, .abgelehnt(.geraetGesperrt))
        XCTAssertEqual(leitung.nachrichten.count, 2)
    }

    @MainActor
    func testAnmeldungNurMitVerbindung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, verbunden: false)
        let ergebnis = await app.browserAnmelden(benutzer: "", kennwort: "")
        XCTAssertNil(ergebnis)
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        let verbunden = Nova(simuliertMit: leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"eingetragen":true,"warum":"ok"}}"#]
        let antwort = await verbunden.browserAnmelden(benutzer: "", kennwort: "")
        XCTAssertEqual(antwort?.eingetragen, true)
        XCTAssertEqual(leitung.nachrichten.count, 1)
    }

    @MainActor
    func testNachrichtUndAntwortOhneDoppelsenden() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Probe","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"OK","zeit":2},"ausgefuehrt":false}}"#]
        XCTAssertFalse(app.senden("   ", gesprochen: false))
        XCTAssertTrue(app.senden("Probe", gesprochen: false))
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.gespraech.beitraege.map(\.nr), [1, 2])
        XCTAssertEqual(leitung.nachrichten.count, 1)
    }

    @MainActor
    func testFreigabeUndAblehnungGetrennt() async throws {
        let frage = Frage(kennung: "", text: "Probe", empfehlung: "", stufe: .faceId,
                          pruefwert: "", laeuft_ab_in: 60)
        for ja in [true, false] {
            let leitung = TestLeitung()
            let app = Nova(simuliertMit: leitung)
            leitung.antworten = [alt, alt]
            await app.beantworten(frage, ja: ja)
            XCTAssertEqual(leitung.nachrichten.count, ja ? 1 : 2)
            let erste = try XCTUnwrap(leitung.nachrichten.first)
            let daten = try JSONDecoder().decode(Koerper<FrageAntwort>.self, from: Data(erste.koerper.utf8))
            XCTAssertEqual(daten.inhalt.entscheidung, ja ? "ja" : "nein")
            XCTAssertEqual(daten.schluessel, ja ? .freigabe : .geraet)
        }
    }
}
#endif
