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
    @MainActor
    func testAntwortFehltDerselbeTextBleibtGesperrt() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        app.chatEntwurf = "Beispiel"
        leitung.antworten = [nil]
        XCTAssertTrue(app.senden("Beispiel", gesprochen: false))
        for _ in 0..<120 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(app.chatEntwurf, "Beispiel")
        XCTAssertTrue(app.chatUngeklaert)
        let anzahl = leitung.nachrichten.count
        app.chatEntwurf = " Beispiel "
        XCTAssertFalse(app.senden(" Beispiel ", gesprochen: false))
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
        let daten = try JSONEncoder().encode(app.schrift)
        let kopie = try JSONDecoder().decode(Schreibstand.self, from: daten)
        XCTAssertTrue(kopie.pruefung?.betrifft("Beispiel") == true)
        app.chatEntwurf = "Anderes Thema"
        XCTAssertFalse(app.chatUngeklaert)
        XCTAssertTrue(app.nachAbbruchGeaendert)
        XCTAssertFalse(app.senden("Anderes Thema", gesprochen: false))
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
    }

    func testZuordnungAuchBeiFalscherUhr() {
        let v = UUID().uuidString
        let merk = ChatPruefung(text: "Probe", nach: 0, vorgang: v)
        let a = Beitrag(nr: 12, wer: "nutzer", text: "Probe", zeit: 1, vorgang: v)
        let b = Beitrag(nr: 14, wer: "nova", text: "Ja", zeit: 1, vorgang: v)
        let anders = Beitrag(nr: 13, wer: "nova", text: "Ja", zeit: 1)
        XCTAssertTrue(merk.passendeAntwort([a, anders, b]))
        XCTAssertFalse(merk.passendeAntwort([a, anders]))
        XCTAssertFalse(merk.passendeAntwort([a, b, b]))
        XCTAssertFalse(merk.passendeAntwort([b, a]))
    }

    func testNurPassendeNeueAntwortZaehlt() {
        let merk = ChatPruefung(text: "Probe", nach: 4)
        let paar = [Beitrag(nr: 5, wer: "nutzer", text: "Probe", zeit: 1),
                    Beitrag(nr: 6, wer: "nova", text: "Ja", zeit: 1)]
        XCTAssertTrue(merk.passendeAntwort(paar))
        let erster = ChatPruefung(text: "Probe", nach: 0, jetzt: Date(timeIntervalSince1970: 1))
        XCTAssertTrue(erster.passendeAntwort(paar))
        let alt = ChatPruefung(text: "Probe", nach: 0, jetzt: Date(timeIntervalSince1970: 100))
        XCTAssertFalse(alt.passendeAntwort(paar))
        XCTAssertFalse(merk.passendeAntwort([paar[0]]))
        XCTAssertFalse(ChatPruefung(text: "Probe", nach: 5).passendeAntwort(paar))
        XCTAssertFalse(ChatPruefung(text: "Neu", nach: 4).passendeAntwort(paar))
    }

    let verlauf = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
    let fragen = #"{"ok":true,"grund":"ok","daten":{"fragen":[]}}"#
    let alt = #"{"ok":false,"grund":"zaehler_alt"}"#

    private let anfang = #"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#
    private let basis = #"{"ok":true,"grund":"ok","daten":{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}}"#

    @MainActor
    func testCedarMitGuthabenpause() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let vorher = await app.vorlesen("Ein Test")
        XCTAssertFalse(vorher.spielbar)
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        let pause = #"{"ok":true,"grund":"ok","daten":{"status":"reserve","ton":""}}"#
        leitung.antworten = [anfang, basis, verlauf, fragen, pause]
        await app.anmelden()
        let ergebnis = await app.vorlesen("Ein Test")
        XCTAssertFalse(ergebnis.spielbar)
        XCTAssertTrue(ergebnis.hinweis.contains("Guthaben"))
        XCTAssertEqual(leitung.nachrichten.count, 5)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<VorleseWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisVorlesen)
        XCTAssertEqual(an.inhalt.text, "Ein Test")
        XCTAssertEqual(NetzVerbindung.grenze(letzte), 13_200_000)
        XCTAssertEqual(NetzVerbindung.grenze(leitung.nachrichten[0]), 400_000)
        XCTAssertNil(app.auftragskarte)
        XCTAssertNil(app.vorschlag)
    }

    @MainActor
    func testCedarAusUndStopp() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        let sprecher = Sprecher()
        sprecher.wahl = "aus"
        sprecher.lies("Test", mit: app)
        XCTAssertFalse(sprecher.spricht)
        sprecher.wahl = "cedar"
        sprecher.lies("Test", mit: app)
        sprecher.stopp()
        await Task.yield()
        XCTAssertFalse(sprecher.spricht)
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testSortierenOhneWeitergabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let gesperrt = await app.ordnen(text: "Probe", bisher: "")
        XCTAssertNil(gesperrt)
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        let antwort = #"{"ok":true,"grund":"ok","daten":{"punkte":[{"art":"Idee","titel":"Malen","wann":"","schritt":"Stifte suchen."}],"frage":"","hinweis":""}}"#
        leitung.antworten = [anfang, basis, verlauf, fragen, antwort]
        await app.anmelden()
        let ergebnis = await app.ordnen(text: "Mal wieder malen", bisher: "")
        XCTAssertEqual(ergebnis?.punkte.first?.titel, "Malen")
        XCTAssertEqual(leitung.nachrichten.count, 5)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<SortierWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisSortieren)
        XCTAssertEqual(an.inhalt.bisher, "")
        XCTAssertEqual(app.basis?.aufgaben.count, 0)
        XCTAssertNil(app.auftragskarte)
        XCTAssertNil(app.vorschlag)
    }

    @MainActor
    func testKartenJaMitFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, basis]
        await app.anmelden()
        let stand = try XCTUnwrap(app.basis)
        let karte = Entwurf(punkte: [Gedanke(art: "Wunsch", titel: "Malen", wann: "", schritt: "Farbe aussuchen.")])
        let plan = try XCTUnwrap(karte.plan(stand, .ja))
        let ok = await app.basisLaden(plan)
        XCTAssertTrue(ok)
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let an = try JSONDecoder().decode(Koerper<BasisWunsch>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(an.art, .basisAendern)
        XCTAssertEqual(an.schluessel, .freigabe)
        XCTAssertEqual(an.inhalt.aktion, "karte_ja")
        XCTAssertTrue(an.inhalt.paket?.contains("Malen") == true)
    }

    @MainActor
    func testOeffnenBeginntEinmalMitFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        let erster = try XCTUnwrap(app.beimOeffnenAnmelden())
        XCTAssertNil(app.beimOeffnenAnmelden())
        await erster.value
        XCTAssertNotNil(app.basis)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertEqual(leitung.nachrichten.count, 4)
        let zweite = try XCTUnwrap(leitung.nachrichten.dropFirst().first)
        let an = try JSONDecoder().decode(Koerper<BasisAnfang>.self, from: Data(zweite.koerper.utf8))
        XCTAssertEqual(an.art, .basisStart)
        XCTAssertEqual(an.schluessel, .freigabe)
    }

    @MainActor
    func testAbbruchBleibtGesperrtBisZumAntippen() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, nil]
        let start = try XCTUnwrap(app.beimOeffnenAnmelden())
        await start.value
        XCTAssertNil(app.basis)
        XCTAssertFalse(app.basisLaedt)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertEqual(leitung.nachrichten.count, 2)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertNotNil(app.basis)
        app.sperren()
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertNil(app.basis)
    }

    @MainActor
    func testEchterHintergrundErlaubtGenauEinenNeuenVersuch() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let veraltet = try XCTUnwrap(app.beimOeffnenAnmelden())
        app.sperren(beimNaechstenOeffnen: true)
        await veraltet.value
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        let neu = try XCTUnwrap(app.beimOeffnenAnmelden())
        await neu.value
        XCTAssertNotNil(app.basis)
        XCTAssertNil(app.beimOeffnenAnmelden())
        app.sperren("Deine Sitzung ist abgelaufen.")
        XCTAssertNil(app.beimOeffnenAnmelden())
    }

    @MainActor
    func testOhneKopplungKeineAnmeldeanfrage() {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, verbunden: false)
        XCTAssertNil(app.beimOeffnenAnmelden())
        XCTAssertTrue(leitung.nachrichten.isEmpty)
    }

    @MainActor
    func testPersoenlicheAnmeldung() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertNotNil(app.basis)
        XCTAssertEqual(leitung.nachrichten.count, 4)
        let zweite = try XCTUnwrap(leitung.nachrichten.dropFirst().first)
        let an = try JSONDecoder().decode(Koerper<BasisAnfang>.self, from: Data(zweite.koerper.utf8))
        XCTAssertEqual(an.art, .basisStart)
        XCTAssertEqual(an.schluessel, .freigabe)
        app.sperren()
        XCTAssertNil(app.basis)
        let nochOffen = await app.basisLaden()
        XCTAssertFalse(nochOffen)
    }

    @MainActor
    func testNurLesenWennJaVeraltet() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, #"{"ok":false,"grund":"abgelaufen"}"#,
                             basis.replacingOccurrences(of: "eins", with: "zwei")]
        await app.anmelden()
        let alt = try XCTUnwrap(app.basis)
        let plan = BasisPlan(alt, "Probeläufe anhalten?", "ki", "aus")
        let erfolg = await app.basisLaden(plan)
        XCTAssertFalse(erfolg)
        XCTAssertEqual(app.basis?.beleg, "zwei")
        let letzte = try XCTUnwrap(leitung.nachrichten.last)
        let neu = try JSONDecoder().decode(Koerper<BasisSitzung>.self, from: Data(letzte.koerper.utf8))
        XCTAssertEqual(neu.art, .basisLesen)
        let wiederholung = await app.basisLaden(plan)
        XCTAssertFalse(wiederholung)
        XCTAssertEqual(leitung.nachrichten.count, 6)
    }

    @MainActor
    func testAnmeldungBeiSperre() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [#"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await app.anmelden()
        XCTAssertNil(app.basis)
        XCTAssertFalse(app.basisMeldung.isEmpty)
        XCTAssertEqual(leitung.nachrichten.count, 1)
    }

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
    private func mitHausSchutz(_ app: Nova, _ leitung: TestLeitung) async {
        let geschuetzt = basis.replacingOccurrences(of: #""kosten":0"#, with: #""kosten":0,"hausFest":true"#)
        leitung.antworten = [anfang, geschuetzt, verlauf, fragen]
        await app.anmelden()
        XCTAssertFalse(app.nurSortieren)
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testAlteVersionSchicktNichtsAnHausOderChat() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen]
        await app.anmelden()
        XCTAssertTrue(app.nurSortieren)
        app.chatEntwurf = "Beispiel"
        XCTAssertFalse(app.senden("Beispiel", gesprochen: false))
        await app.hausLaden()
        let frage = Frage(kennung: "nova-probe", text: "Probe", empfehlung: "", stufe: .faceId,
                          pruefwert: "", laeuft_ab_in: 60)
        await app.beantworten(frage, ja: true)
        XCTAssertTrue(app.zumSortieren("Beispiel", gesprochen: true))
        XCTAssertTrue(app.chatEntwurf.isEmpty)
        XCTAssertEqual(app.gedankenText, "Beispiel")
        XCTAssertEqual(app.startAbholen(), true)
        XCTAssertNil(app.startAbholen())
        app.chatEntwurf = "Zweiter Text"
        XCTAssertFalse(app.zumSortieren("Zweiter Text", gesprochen: false))
        XCTAssertEqual(app.gedankenText, "Beispiel")
        XCTAssertEqual(app.chatEntwurf, "Zweiter Text")
        XCTAssertEqual(leitung.nachrichten.count, 4)
    }

    @MainActor
    func testNachrichtUndAntwortOhneDoppelsenden() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Probe","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"OK","zeit":2},"ausgefuehrt":false}}"#]
        app.chatEntwurf = "Probe"
        XCTAssertFalse(app.senden("   ", gesprochen: false))
        XCTAssertTrue(app.senden("Probe", gesprochen: false))
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, "")
        XCTAssertEqual(app.gespraech.beitraege.map(\.nr), [1, 2])
        XCTAssertEqual(leitung.nachrichten.count, 5)
    }

    @MainActor
    func testEntwurfOhneNetzUndBeiSperre() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        let lang = String(repeating: "Wort ", count: 2399) + "Ende!"
        app.chatEntwurf = lang
        app.gedankenText = "Eigener Entwurf"
        app.sperren()
        XCTAssertEqual(app.chatEntwurf, lang)
        XCTAssertEqual(app.gedankenText, "Eigener Entwurf")
        XCTAssertFalse(app.senden(lang + "!", gesprochen: true))
        XCTAssertTrue(leitung.nachrichten.isEmpty)
        XCTAssertFalse(app.senden(lang, gesprochen: true))
        await mitHausSchutz(app, leitung)
        XCTAssertFalse(app.senden(lang + "!", gesprochen: true))
        XCTAssertEqual(leitung.nachrichten.count, 4)
        XCTAssertTrue(app.senden(lang, gesprochen: true))
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNotNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, lang)
        XCTAssertEqual(app.gedankenText, "Eigener Entwurf")
    }

    @MainActor
    func testNeueEingabeBleibtStehen() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Probe","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"OK","zeit":2},"ausgefuehrt":false}}"#]
        app.chatEntwurf = "Probe"
        XCTAssertTrue(app.senden("Probe", gesprochen: true))
        app.chatEntwurf = "Schon weitergeschrieben"
        for _ in 0..<100 {
            if app.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(app.unterwegs)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.chatEntwurf, "Schon weitergeschrieben")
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
