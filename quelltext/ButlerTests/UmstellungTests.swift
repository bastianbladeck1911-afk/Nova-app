import XCTest
@testable import Butler

#if DEBUG && APP_TESTS && targetEnvironment(simulator)

// Nur erfundene Werte. Die Leitung liegt im Speicher und hat keinen Endpunkt.
private final class UmstellLeitung: Verbindung {
    var antworten: [String?] = []
    private(set) var nachrichten: [Nachricht] = []

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        nachrichten.append(nachricht)
        guard !antworten.isEmpty, let text = antworten.removeFirst() else { throw URLError(.notConnectedToInternet) }
        return Data(text.utf8)
    }

    var arten: [String] {
        nachrichten.map { n in
            let k = try? JSONSerialization.jsonObject(with: Data(n.koerper.utf8)) as? [String: Any]
            return k?["art"] as? String ?? "unlesbar"
        }
    }
}

final class UmstellungTests: XCTestCase {
    private let a = "00aa11bb22cc33dd", b = "0123456789abcdef", c = "fedcba9876543210"
    private let anfang = #"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#
    private let basis = #"{"ok":true,"grund":"ok","daten":{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}}"#
    private let verlauf = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
    private let karte = #"{"nummer":"aaaaaaaaaaaaaaaa","pruefwert":"probe","fassung":1,"bis":1100,"laeuft_ab_in":100,"was":"Probe prüfen","warum":"","fertig_wenn":"Geprüft","original":"Erfundener Testauftrag","eingefuegt":false}"#

    private func vermerk(_ kennung: String, _ zeit: Int) -> Umstellungsvermerk {
        Umstellungsvermerk(zustand: "verfallen", fassung: 1, kennung: kennung, zeit: zeit,
                           pruefwert: Umstellungsvermerk.anzeigewert(kennung: kennung, zeit: zeit))
    }

    private func feld(_ kennung: String, _ zeit: Int) -> String {
        #","umstellung":{"zustand":"verfallen","fassung":1,"kennung":""# + kennung + #"","zeit":"# + String(zeit)
            + #","pruefwert":""# + Umstellungsvermerk.anzeigewert(kennung: kennung, zeit: zeit) + #""}"#
    }

    private func fragen(_ karten: String = "", _ zusatz: String = "", abschluesse: Bool = true) -> String {
        #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":["# + karten + "]"
            + (abschluesse ? #","abschluesse":[]"# : "") + zusatz + "}}"
    }

    private func leeren(_ bindung: String) throws {
        let ort = try Umstellungshinweis.datei(bindung)
        try? FileManager.default.removeItem(at: ort)
    }

    /// Lokale Öffnung wie am iPhone: Der Nova-Server ist nicht erreichbar, die nachgebildete Gesichtsprüfung stimmt.
    @MainActor
    private func lokalOeffnen(_ n: Nova, _ l: UmstellLeitung, _ bindung: String) async throws {
        // Ausschließlich fiktive Simulationsinstanz; dieselbe bereits Mac-geprüfte Testnaht wie R7.
        try await lokalOeffnenNachgebildet(n, l, bindung)
    }

    @MainActor
    private func lokalOeffnenNachgebildet(_ n: Nova, _ l: UmstellLeitung, _ bindung: String) async throws {
        let buch = try Aufgabenbuch.datei(bindung)
        if !FileManager.default.fileExists(atPath: buch.path) { try Aufgabenbuch().speichern(buch) }
        if n.stand != .nichtErreichbar {
            l.antworten = [nil]
            await n.anmelden()
        }
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.nurAufgaben)
    }

    private func lesen(_ text: String) throws -> Fragen {
        struct Huelle: Decodable { let daten: Fragen }
        return try JSONDecoder().decode(Huelle.self, from: Data(text.utf8)).daten
    }

    // MARK: Vermerk des Dienstes

    func testNurEinVollstaendigerVermerkDieserFassungGilt() throws {
        // Der Wert stammt aus der Rechnung des Dienstes (umstellung.anzeigewert) für dieselben erfundenen Angaben.
        XCTAssertEqual(Umstellungsvermerk.anzeigewert(kennung: a, zeit: 1_798_000_000),
                       "e590796e97ed14c8aecf9678d70f614a296e0761f828e7fc04a8e82c00453f29")
        let gut = vermerk(a, 2000)
        XCTAssertEqual(gut.geprueft?.kennung, a)
        XCTAssertEqual(gut.geprueft?.zeit, 2000)
        var falsch = [Umstellungsvermerk]()
        for zustand in ["", "unklar", "keine", "ok", "leer", "Verfallen"] {
            var v = gut; v.zustand = zustand; falsch.append(v)
        }
        for fassung in [nil, 0, 2] as [Int?] { var v = gut; v.fassung = fassung; falsch.append(v) }       // veraltet oder fremd
        for kennung in [nil, "", "00AA11BB22CC33DD", "00aa11bb22cc33d", "00aa11bb22cc33dd0", "00aa11bb22cc33dg", b] as [String?] {
            var v = gut; v.kennung = kennung; falsch.append(v)
        }
        for zeit in [nil, 0, -5, 2001] as [Int?] { var v = gut; v.zeit = zeit; falsch.append(v) }
        for wert in [nil, "", String(repeating: "0", count: 64)] as [String?] { var v = gut; v.pruefwert = wert; falsch.append(v) }   // fehlender Beleg
        // Auch mit in sich stimmigem Prüfwert: falsche Form der Kennung oder eine unmögliche Zeit gelten nicht.
        for kennung in ["", "00AA11BB22CC33DD", "00aa11bb22cc33d", "00aa11bb22cc33dd0", "00aa11bb22cc33dg", "00aa11bb 2cc33dd"] { falsch.append(vermerk(kennung, 2000)) }
        for zeit in [0, -5, 1 << 40] { falsch.append(vermerk(a, zeit)) }
        for v in falsch {
            XCTAssertNil(v.geprueft, "\(v)")
            var h = Umstellungshinweis()
            h.uebernehmen(v)
            XCTAssertEqual(h.anzeige, .unklar, "\(v)")
            XCTAssertNil(h.kennung)
        }
    }

    func testUnlesbaresFeldIstUnklarUndFehlendesFeldKeineAussage() throws {
        XCTAssertNil(try lesen(fragen()).umstellung)
        XCTAssertNil(try lesen(fragen("", #","umstellung":null"#)).umstellung)
        XCTAssertEqual(try lesen(fragen("", feld(a, 2000))).umstellung, vermerk(a, 2000))
        for kaputt in [#""verfallen""#, "5", "true", "[]", "{}", #"{"zustand":7}"#, #"{"zustand":"verfallen","kennung":5,"zeit":"x","fassung":"1"}"#] {
            let liste = try lesen(fragen(karte, #","umstellung":"# + kaputt))
            XCTAssertEqual(liste.auftraege?.count, 1, "Die übrige Antwort bleibt lesbar: " + kaputt)
            XCTAssertNil(try XCTUnwrap(liste.umstellung).geprueft, kaputt)
        }
    }

    // MARK: Ein Hinweis, Wiederholung, Konflikt

    func testHoechstensEinHinweisWiederholungUndKonflikte() {
        var h = Umstellungshinweis()
        XCTAssertEqual(h.anzeige, .keine)
        XCTAssertFalse(h.verstehen(a))
        h.uebernehmen(nil)
        XCTAssertEqual(h, Umstellungshinweis())
        for _ in 0..<5 { h.uebernehmen(vermerk(a, 2000)) }
        XCTAssertEqual(h.anzeige, .verfallen(kennung: a, zeit: 2000))
        let einmal = h
        // Gefälscht, veraltet oder widersprüchlich: Der gezeigte Hinweis bleibt genau der eine.
        h.uebernehmen(Umstellungsvermerk(zustand: "unklar"))
        XCTAssertEqual(h.anzeige, einmal.anzeige)
        h.uebernehmen(vermerk(a, 2500))                              // dieselbe Kennung, andere Zeit
        XCTAssertEqual(h.anzeige, einmal.anzeige)
        h.uebernehmen(vermerk(b, 1999))                              // älterer Vermerk
        h.uebernehmen(vermerk(b, 2000))                              // gleich alt, andere Kennung
        XCTAssertEqual(h.anzeige, einmal.anzeige)
        XCTAssertFalse(h.verstehen(b), "Bestätigt wird nur, was zu sehen ist")
        XCTAssertEqual(h.anzeige, einmal.anzeige)
        XCTAssertTrue(h.verstehen(a))
        XCTAssertFalse(h.verstehen(a), "Die Bestätigung gilt einmal")
        XCTAssertEqual(h.anzeige, .keine)
        for _ in 0..<5 { h.uebernehmen(vermerk(a, 2000)) }           // erneutes Verbinden zeigt ihn nicht wieder
        XCTAssertEqual(h.anzeige, .keine)
        h.uebernehmen(vermerk(a, 2500))
        XCTAssertEqual(h.anzeige, .unklar, "Ein Widerspruch zum bestätigten Vermerk wird nie still geschluckt")
        h.uebernehmen(nil)
        XCTAssertEqual(h.anzeige, .keine)
        h.uebernehmen(Umstellungsvermerk(zustand: "verfallen", fassung: 2, kennung: c, zeit: 3000,
                                         pruefwert: Umstellungsvermerk.anzeigewert(kennung: c, zeit: 3000)))
        XCTAssertEqual(h.anzeige, .unklar)
        XCTAssertEqual(h.kennung, a)
        h.uebernehmen(vermerk(c, 3000))                              // eine spätere Umstellung: wieder genau ein Hinweis
        XCTAssertEqual(h.anzeige, .verfallen(kennung: c, zeit: 3000))
        XCTAssertFalse(h.verstanden)
    }

    func testTexteSindKlarUndBehauptenNichts() {
        var h = Umstellungshinweis()
        XCTAssertEqual([h.titel, h.text, h.fuss], ["", "", ""])
        h.uebernehmen(vermerk(a, 1_798_106_040))
        XCTAssertEqual(h.titel, "Frühere Auftragskarten sind verfallen")
        XCTAssertEqual(h.fuss, "Kennung der Umstellung: 00AA-11BB-22CC-33DD")
        XCTAssertEqual(Umstellungshinweis.zeittext(1_798_106_040, zone: TimeZone(identifier: "Europe/Berlin")!), "24.12.2026 um 10:54 Uhr")
        XCTAssertEqual(h.text, "Nova wurde am " + Umstellungshinweis.zeittext(1_798_106_040) + " umgestellt. "
            + "Auftragskarten, die davor noch offen waren, gelten nicht mehr. Ob eine offen war, ist nicht bekannt. "
            + "Nova sendet beim Wechsel nichts erneut. Prüfe frühere Ergebnisse, bevor du den Auftrag noch einmal erteilst.")
        // Kein allgemeiner Satz darüber, was vor der Umstellung an Zero ging, und keine Empfehlung, blind neu zu erteilen.
        for text in [h.text, Auftragsliste.vorUmstellung, Auftragsliste.vorUmstellungGefuehrt] {
            for verboten in ["nichts an Zero", "übergeben", "selbst einmal neu", "stelle ihn", "neu stellen", "hole nichts nach"] {
                XCTAssertFalse(text.contains(verboten), verboten)
            }
        }
        XCTAssertTrue(Auftragsliste.vorUmstellung.hasSuffix("Nova sendet beim Wechsel nichts erneut. Prüfe frühere Ergebnisse, bevor du den Auftrag noch einmal erteilst."))
        h.uebernehmen(Umstellungsvermerk(zustand: "unklar"))
        var u = Umstellungshinweis()
        u.uebernehmen(Umstellungsvermerk(zustand: "unklar"))
        XCTAssertEqual(u.titel, "Umstellung nicht prüfbar")
        XCTAssertEqual(u.fuss, "")
        for text in [h.titel + h.text, u.titel + u.text] {
            for verboten in ["erledigt", "angekommen", "erfolgreich", "keine offenen", "alles in Ordnung", "übernommen", "automatisch", "Erfundener"] {
                XCTAssertFalse(text.contains(verboten), verboten)
            }
        }
    }

    // MARK: Ablage auf dem Gerät

    func testAblageOhneInhalteUndUnlesbarIstNieLeer() throws {
        try leeren("Umstellung-Ablage")
        let ort = try Umstellungshinweis.datei("Umstellung-Ablage")
        XCTAssertEqual(Umstellungshinweis.lesen(ort), Umstellungshinweis(), "Ohne Datei gibt es noch keinen Stand")
        var h = Umstellungshinweis()
        h.uebernehmen(vermerk(a, 2000))
        try h.sichern(ort)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), h)
        let roh = try JSONSerialization.jsonObject(with: Data(contentsOf: ort)) as? [String: Any]
        XCTAssertEqual(Set(roh?.keys.map { $0 } ?? []), ["stand", "kennung", "zeit", "verstanden"])
        XCTAssertTrue(h.verstehen(a))
        try h.sichern(ort)
        XCTAssertEqual(Umstellungshinweis.lesen(ort).anzeige, .keine)
        XCTAssertTrue(Umstellungshinweis.lesen(ort).verstanden)
        // Der flüchtige Teil wird nie gespeichert.
        h.uebernehmen(Umstellungsvermerk(zustand: "unklar"))
        try h.sichern(ort)
        XCTAssertFalse(Umstellungshinweis.lesen(ort).unklar)
        for kaputt in ["", "{", "[]", #"{"stand":2,"verstanden":false}"#, #"{"stand":1,"verstanden":true}"#,
                       #"{"stand":1,"kennung":"XYZ","zeit":5,"verstanden":true}"#, #"{"stand":1,"kennung":"00aa11bb22cc33dd","verstanden":true}"#,
                       String(repeating: " ", count: 2_001)] {
            try Data(kaputt.utf8).write(to: ort)
            XCTAssertEqual(Umstellungshinweis.lesen(ort).anzeige, .unklar, kaputt)
        }
        XCTAssertThrowsError(try Umstellungshinweis.datei("../fremd"))
        XCTAssertThrowsError(try Umstellungshinweis.datei(""))
        try leeren("Umstellung-Ablage")
    }

    // MARK: In der App

    @MainActor
    func testHinweisNachNeustartOfflineUndEinmaligeBestaetigung() async throws {
        let bindung = "Umstellung-Neustart"
        try leeren(bindung)
        let l = UmstellLeitung()
        let erst = Nova(simuliertMit: l, testbindung: bindung)
        XCTAssertEqual(erst.umstellung.anzeige, .keine)
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await erst.anmelden()
        XCTAssertEqual(erst.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        for _ in 0..<3 {                                              // Wiederholung: weiter genau ein Hinweis
            l.antworten = [verlauf, fragen("", feld(a, 2000))]
            await erst.auffrischen()
        }
        XCTAssertEqual(erst.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        l.antworten = [nil]                                           // Netzabbruch mitten im Betrieb
        await erst.auffrischen()
        XCTAssertEqual(erst.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))

        // App neu geöffnet, ohne Netz: Der Hinweis steht sofort da, noch vor jeder Anmeldung.
        let offline = UmstellLeitung()
        let wieder = Nova(simuliertMit: offline, testbindung: bindung)
        XCTAssertEqual(wieder.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        offline.antworten = [nil]
        await wieder.anmelden()
        XCTAssertEqual(wieder.stand, .nichtErreichbar)
        XCTAssertEqual(wieder.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        // Runde 12: Gemerkt ist der Hinweis, zu sehen und zu bestätigen aber erst nach Face ID auf diesem iPhone.
        XCTAssertNil(wieder.umstellungOffen(vordergrund: true))
        wieder.umstellungVerstanden(a)
        XCTAssertEqual(wieder.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        try await lokalOeffnen(wieder, offline, bindung)
        let gesendet = offline.nachrichten.count
        wieder.umstellungVerstanden(b)                                // falsche Kennung: nichts passiert
        XCTAssertEqual(wieder.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        wieder.umstellungVerstanden(a)
        wieder.umstellungVerstanden(a)
        XCTAssertEqual(wieder.umstellung.anzeige, .keine)
        XCTAssertEqual(offline.nachrichten.count, gesendet, "Die Bestätigung sendet nichts")

        // Erneut geöffnet und wieder verbunden: derselbe Vermerk erscheint nicht noch einmal, ein späterer schon.
        let l3 = UmstellLeitung()
        let dritte = Nova(simuliertMit: l3, testbindung: bindung)
        XCTAssertEqual(dritte.umstellung.anzeige, .keine)
        l3.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await dritte.anmelden()
        XCTAssertEqual(dritte.umstellung.anzeige, .keine)
        l3.antworten = [verlauf, fragen("", #","umstellung":{"zustand":"unklar"}"#)]
        await dritte.auffrischen()
        XCTAssertEqual(dritte.umstellung.anzeige, .unklar)
        l3.antworten = [verlauf, fragen()]
        await dritte.auffrischen()
        XCTAssertEqual(dritte.umstellung.anzeige, .keine)
        l3.antworten = [verlauf, fragen("", feld(c, 3000))]
        await dritte.auffrischen()
        XCTAssertEqual(dritte.umstellung.anzeige, .verfallen(kennung: c, zeit: 3000))
        // Eine andere Kopplung sieht den Stand dieser Kopplung nicht.
        try leeren("Umstellung-Andere")
        XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: "Umstellung-Andere").umstellung.anzeige, .keine)
        // In allen drei Läufen ging nie etwas anderes hinaus als Anmeldung und Abruf.
        for art in l.arten + offline.arten + l3.arten {
            XCTAssertTrue(["basis_anfrage", "basis_start", "verlauf_holen", "fragen_holen"].contains(art), art)
        }
        try leeren(bindung)
        try? FileManager.default.removeItem(at: Aufgabenbuch.datei(bindung))
    }

    @MainActor
    func testFruehereKarteVerschwindetOhneErfolgsmeldungUndOhneAntwort() async throws {
        for fall in ["Umstellung", "ohne Vermerk", "neuere Karte", "unvollständig", "gefälscht"] {
            let bindung = "Umstellung-Karte"
            try leeren(bindung)
            let l = UmstellLeitung()
            let n = Nova(simuliertMit: l, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 1000) })
            l.antworten = [anfang, basis, verlauf, fragen(karte)]
            await n.anmelden()
            XCTAssertEqual(n.auftragsliste.sichtbar.count, 1, fall)
            XCTAssertEqual(n.umstellung.anzeige, .keine)
            switch fall {
            case "Umstellung": l.antworten = [verlauf, fragen("", feld(a, 2000))]
            case "ohne Vermerk": l.antworten = [verlauf, fragen()]
            case "neuere Karte": l.antworten = [verlauf, fragen("", feld(a, 1050))]        // Karte gilt bis 1100, also nach der Umstellung
            case "unvollständig": l.antworten = [verlauf, fragen("", feld(a, 2000), abschluesse: false)]
            default: l.antworten = [verlauf, fragen("", feld(a, 2000).replacingOccurrences(of: #""fassung":1"#, with: #""fassung":9"#))]
            }
            await n.auffrischen()
            if fall == "Umstellung" {
                XCTAssertTrue(n.auftragsliste.offen.isEmpty)
                XCTAssertFalse(n.auftragsliste.wartet)
                XCTAssertEqual(n.auftragsliste.hinweis, "", "Weder „angekommen“ noch „abgelehnt“: Dafür steht der eine Hinweis")
                XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
                // Eine verspätete alte Liste bringt die Karte nicht zurück.
                l.antworten = [verlauf, fragen(karte, feld(a, 2000))]
                await n.auffrischen()
                XCTAssertTrue(n.auftragsliste.offen.isEmpty)
            } else {
                XCTAssertEqual(n.auftragsliste.offen.count, 1, fall)
                if let offen = n.auftragsliste.offen.first { XCTAssertTrue(n.auftragsliste.gesperrt(offen), fall) }
                XCTAssertFalse(n.auftragsliste.hinweis.isEmpty, fall)
                XCTAssertEqual(n.umstellung.anzeige, ["ohne Vermerk": .keine, "gefälscht": .unklar][fall] ?? .verfallen(kennung: a, zeit: fall == "neuere Karte" ? 1050 : 2000), fall)
            }
            XCTAssertFalse(l.arten.contains("auftrag_antwort"), fall)
            XCTAssertFalse(l.arten.contains("chat_senden"), fall)
            XCTAssertEqual(l.arten.count, 6 + (fall == "Umstellung" ? 2 : 0), fall)
            try leeren(bindung)
        }
    }

    func testKartenlisteRaeumtNurBestaetigtUndNieEineLaufendeAntwort() throws {
        let k = try JSONDecoder().decode(AuftragKarte.self, from: Data(karte.utf8))
        var liste = Auftragsliste()
        liste.aufnehmen(k)
        // Unvollständige Antwort des Dienstes: nichts verschwindet.
        liste.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: nil))
        liste.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: nil, abschluesse: []))
        XCTAssertEqual(liste.offen, [k])
        // Der Dienst führt die Karte noch: Sie bleibt.
        liste.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [k], abschluesse: []))
        XCTAssertEqual(liste.offen, [k])
        // Die Antwort auf diese Karte ist gerade unterwegs: Sie bleibt und bleibt gesperrt.
        XCTAssertTrue(liste.beginnen(k))
        liste.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: []))
        XCTAssertEqual(liste.offen, [k])
        XCTAssertTrue(liste.gesperrt(k))
        liste.offenLassen(k)
        let warnung = liste.hinweis
        XCTAssertFalse(warnung.isEmpty)
        // Vollständig bestätigt und nicht mehr geführt: Sie verschwindet. Ein fremder Hinweis bleibt stehen.
        liste.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: []))
        XCTAssertTrue(liste.offen.isEmpty)
        XCTAssertFalse(liste.wartet)
        XCTAssertEqual(liste.hinweis, warnung)
        liste.aufnehmen(k)
        XCTAssertTrue(liste.offen.isEmpty, "Dieselbe Nummer kommt in dieser Sitzung nicht zurück")
    }

    // MARK: Runde 11 · nach der Bestätigung, Speicherfehler, Trennen, neue Kopplung

    private let neuereKarte = #"{"nummer":"bbbbbbbbbbbbbbbb","pruefwert":"probe","fassung":1,"bis":2100,"laeuft_ab_in":100,"was":"Neue Probe","warum":"","fertig_wenn":"Geprüft","original":"Erfundener neuer Testauftrag","eingefuegt":false}"#
    private let erlaubteArten = ["basis_anfrage", "basis_start", "verlauf_holen", "fragen_holen"]

    /// Der Hinweis ist längst bestätigt. Eine alte Karte, die erst danach geklärt wird, verschwindet trotzdem,
    /// mit einem Satz statt wortlos; taucht sie später wieder auf, ist sie nie freigebbar.
    @MainActor
    func testAlteKarteNachBestaetigtemHinweisUndSpaetereWiedereinblendung() async throws {
        let bindung = "Umstellung-Danach"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 1000) })
        l.antworten = [anfang, basis, verlauf, fragen(karte)]
        await n.anmelden()
        XCTAssertEqual(n.auftragsliste.sichtbar.count, 1)
        // Der Vermerk kommt mit unvollständiger Liste: Hinweis ja, die Karte bleibt gesperrt stehen.
        l.antworten = [verlauf, fragen("", feld(a, 2000), abschluesse: false)]
        await n.auffrischen()
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertEqual(n.auftragsliste.offen.count, 1)
        n.umstellungVerstanden(a)
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        l.antworten = [verlauf, fragen("", "", abschluesse: false)]   // weiter unvollständig, jetzt ohne Feld: nichts verschwindet
        await n.auffrischen()
        XCTAssertEqual(n.auftragsliste.offen.count, 1)
        if let alt = n.auftragsliste.offen.first { XCTAssertTrue(n.auftragsliste.gesperrt(alt)) }
        XCTAssertNotEqual(n.auftragsliste.hinweis, Auftragsliste.vorUmstellung)
        // Vollständige Liste nach der Bestätigung, ohne Feld: Es gilt die gemerkte Umstellung.
        l.antworten = [verlauf, fragen()]
        await n.auffrischen()
        XCTAssertTrue(n.auftragsliste.offen.isEmpty)
        XCTAssertFalse(n.auftragsliste.wartet)
        XCTAssertEqual(n.auftragsliste.hinweis, Auftragsliste.vorUmstellung, "Keine Karte verschwindet wortlos, wenn der Hinweis nicht mehr steht")
        XCTAssertEqual(n.umstellung.anzeige, .keine, "Der bestätigte Hinweis kommt dafür nicht zurück")
        l.antworten = [verlauf, fragen(karte, feld(a, 2000))]         // verspätete alte Liste in derselben Sitzung
        await n.auffrischen()
        XCTAssertTrue(n.auftragsliste.offen.isEmpty)
        // Dieselbe Kennung mit älterer oder anderer Zeit, ein älterer fremder Vermerk: Der gemerkte Stand bleibt.
        l.antworten = [verlauf, fragen("", feld(a, 1500))]
        await n.auffrischen()
        XCTAssertEqual(n.umstellung.anzeige, .unklar)
        l.antworten = [verlauf, fragen("", feld(b, 1500))]
        await n.auffrischen()
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        XCTAssertEqual([Umstellungshinweis.lesen(ort).kennung, String(Umstellungshinweis.lesen(ort).zeit ?? 0)], [a, "2000"])
        XCTAssertTrue(Umstellungshinweis.lesen(ort).verstanden)

        // App neu geöffnet. Der Dienst führt die alte Karte wieder (etwa ein zurückgespielter Stand), daneben eine neue.
        let l2 = UmstellLeitung()
        let wieder = Nova(simuliertMit: l2, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 1000) })
        XCTAssertEqual(wieder.umstellung.anzeige, .keine)
        l2.antworten = [anfang, basis, verlauf, fragen(karte + "," + neuereKarte)]
        await wieder.anmelden()
        XCTAssertEqual(wieder.umstellung.anzeige, .keine)
        XCTAssertEqual(wieder.auftragsliste.offen.map(\.nummer), ["aaaaaaaaaaaaaaaa", "bbbbbbbbbbbbbbbb"])
        let alt = try XCTUnwrap(wieder.auftragsliste.offen.first), neu = try XCTUnwrap(wieder.auftragsliste.offen.last)
        XCTAssertTrue(wieder.auftragsliste.gesperrt(alt), "Eine Karte von vor der Umstellung ist nie freigebbar")
        XCTAssertFalse(wieder.auftragsliste.gesperrt(neu), "Eine Karte von danach bleibt unberührt")
        XCTAssertEqual(wieder.auftragsliste.hinweis, Auftragsliste.vorUmstellungGefuehrt)
        let gesendet = l2.nachrichten.count
        await wieder.auftragBeantworten(alt, ja: true)
        await wieder.auftragBeantworten(alt, ja: false)
        XCTAssertEqual(l2.nachrichten.count, gesendet, "Zur gesperrten alten Karte geht keine Antwort hinaus")
        for _ in 0..<2 {                                              // Wiederholung hebt die Sperre nicht auf
            l2.antworten = [verlauf, fragen(karte + "," + neuereKarte, feld(a, 2000))]
            await wieder.auffrischen()
            XCTAssertTrue(wieder.auftragsliste.gesperrt(alt))
            XCTAssertFalse(wieder.auftragsliste.gesperrt(neu))
            XCTAssertEqual(wieder.umstellung.anzeige, .keine)
        }
        for art in l.arten + l2.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    func testKartenlisteSperrtGefuehrteAlteKarteUndSagtEinenSatzOhneHinweis() throws {
        let alt = try JSONDecoder().decode(AuftragKarte.self, from: Data(karte.utf8))
        let neu = try JSONDecoder().decode(AuftragKarte.self, from: Data(neuereKarte.utf8))
        var ohneFrist = alt
        ohneFrist.bis = nil
        var liste = Auftragsliste()
        liste.aufnehmen(alt)
        liste.aufnehmen(neu)
        liste.sperren(vor: 1099)                                      // beide gelten noch nach dieser Zeit
        XCTAssertFalse(liste.gesperrt(alt))
        liste.sperren(vor: 1100)
        XCTAssertTrue(liste.gesperrt(alt))
        XCTAssertFalse(liste.gesperrt(neu))
        XCTAssertFalse(liste.beginnen(alt))
        XCTAssertEqual(liste.hinweis, Auftragsliste.vorUmstellungGefuehrt)
        var zweite = Auftragsliste()                                  // ohne bekannte Frist wird eine geführte Karte nicht geraten
        zweite.aufnehmen(ohneFrist)
        zweite.sperren(vor: 5000)
        XCTAssertFalse(zweite.gesperrt(ohneFrist))
        XCTAssertEqual(zweite.hinweis, "")
        var dritte = Auftragsliste()                                  // laufende Antwort bleibt unberührt
        dritte.aufnehmen(alt)
        XCTAssertTrue(dritte.beginnen(alt))
        dritte.sperren(vor: 5000)
        XCTAssertTrue(dritte.imVersand(alt.nummer))
        // Verschwinden ohne stehenden Hinweis: ein Satz. Mit stehendem Hinweis: keiner.
        var vierte = Auftragsliste()
        vierte.aufnehmen(alt)
        vierte.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: nil), hinweisSteht: false)
        XCTAssertEqual([vierte.offen.count, vierte.hinweis.count], [1, 0])
        vierte.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: []), hinweisSteht: false)
        XCTAssertTrue(vierte.offen.isEmpty)
        XCTAssertEqual(vierte.hinweis, Auftragsliste.vorUmstellung)
        var fuenfte = Auftragsliste()
        fuenfte.aufnehmen(alt)
        fuenfte.verfallen(vor: 2000, bestaetigt: Fragen(fragen: [], auftraege: [], abschluesse: []), hinweisSteht: true)
        XCTAssertEqual(fuenfte.hinweis, "")
    }

    /// Lässt sich der Stand nicht speichern, bleibt der Hinweis stehen und gilt nie als bestätigt.
    @MainActor
    func testSpeicherfehlerBehauptetNieBestaetigtUndWirdNachgeholt() async throws {
        let bindung = "Umstellung-Speicher"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        let fm = FileManager.default
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        try fm.createDirectory(at: ort, withIntermediateDirectories: false)   // die Ablage ist versperrt: Schreiben scheitert
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await n.anmelden()
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "Der Hinweis steht auch ohne Ablage")
        let gesendet = l.nachrichten.count
        n.umstellungVerstanden(a)
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "Ohne gespeicherte Bestätigung bleibt er stehen")
        XCTAssertEqual(n.meldung, "Das ließ sich nicht speichern. Der Hinweis bleibt stehen.")
        XCTAssertEqual(l.nachrichten.count, gesendet)
        // Offline-Kaltstart mit weiter versperrter Ablage: „nicht prüfbar“, nie „nichts gewesen“ und nie „bestätigt“.
        let offline = UmstellLeitung()
        let kalt = Nova(simuliertMit: offline, testbindung: bindung)
        XCTAssertEqual(kalt.umstellung.anzeige, .unklar)
        offline.antworten = [nil]
        await kalt.anmelden()
        XCTAssertEqual(kalt.umstellung.anzeige, .unklar)
        kalt.umstellungVerstanden(a)
        XCTAssertEqual(kalt.umstellung.anzeige, .unklar)
        // Die Ablage geht wieder: Der nächste Abruf holt das Schreiben nach, die Bestätigung hält über den Neustart.
        try fm.removeItem(at: ort)
        l.antworten = [verlauf, fragen("", feld(a, 2000))]
        await n.auffrischen()
        XCTAssertEqual(Umstellungshinweis.lesen(ort).anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: bindung).umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        n.umstellungVerstanden(a)
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: bindung).umstellung.anzeige, .keine)
        for art in l.arten + offline.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    /// Feste synthetische Zustandsmarke: Die CI darf nur diese drei Kategorien und den bekannten Testpunkt ausgeben.
    private func pruefAnzeige(_ ist: Umstellungshinweis.Anzeige, _ soll: Umstellungshinweis.Anzeige,
                              _ marke: String, file: StaticString = #filePath, line: UInt = #line) {
        func art(_ a: Umstellungshinweis.Anzeige) -> String {
            switch a {
            case .keine: return "KEINE"
            case .unklar: return "UNKLAR"
            case .verfallen: return "VERFALLEN"
            }
        }
        XCTAssertEqual(ist, soll, "\(marke) IST-\(art(ist)) SOLL-\(art(soll))", file:file, line:line)
    }

    func testLeseortBleibtReinUndSchreibschutzVerdecktNichts() throws {
        let bindung = "Umstellung-Leseort-" + UUID().uuidString
        let ort = try Umstellungshinweis.datei(bindung)
        let fm = FileManager.default
        let ordner = ort.deletingLastPathComponent().path
        let original = Data("{".utf8)
        try original.write(to: ort)
        defer { try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: ordner); try? fm.removeItem(at: ort) }
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o555)], ofItemAtPath: ordner)
        let vorher = try fm.contentsOfDirectory(atPath: ordner).sorted()
        let attributes = try fm.attributesOfItem(atPath: ordner)
        let lesbar = try Umstellungshinweis.leseort(bindung)
        XCTAssertEqual(lesbar, ort, "R12-READPATH-PURE")
        pruefAnzeige(Umstellungshinweis.lesen(lesbar).anzeige, .unklar, "R12-READPATH-PURE")
        XCTAssertEqual(try Data(contentsOf: ort), original, "R12-READPATH-PURE")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: ordner).sorted(), vorher, "R12-READPATH-PURE")
        XCTAssertEqual(try fm.attributesOfItem(atPath: ordner)[.posixPermissions] as? NSNumber, attributes[.posixPermissions] as? NSNumber)
        let fehlend = try Umstellungshinweis.leseort(bindung + "-fehlt")
        XCTAssertFalse(fm.fileExists(atPath: fehlend.path))
        pruefAnzeige(Umstellungshinweis.lesen(fehlend).anzeige, .keine, "R12-READPATH-PURE")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: ordner).sorted(), vorher, "R12-READPATH-PURE")
    }

    func testBackupAusschlussVorSchreibenUndFalscherDateityp() throws {
        // Ausschließlich eigener temporärer Ordner, nie die gemeinsame App-Ablage oder ein echtes Konto.
        let fm = FileManager.default
        let basis = try fm.url(for:.applicationSupportDirectory, in:.userDomainMask, appropriateFor:nil, create:true)
        let ordner = basis.appendingPathComponent("Umstellung-Probe-" + UUID().uuidString, isDirectory:true)
        let ort = ordner.appendingPathComponent("probe.json")
        try fm.createDirectory(at:ordner, withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:ordner) }
        var h = Umstellungshinweis(); h.uebernehmen(vermerk(a,2000))
        #if os(iOS)
        var verzeichnis = ordner
        var werte = URLResourceValues(); werte.isExcludedFromBackup = false
        try verzeichnis.setResourceValues(werte)
        XCTAssertNotEqual(try verzeichnis.resourceValues(forKeys:[.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        #endif
        try h.sichern(ort)
        #if os(iOS)
        let frisch = URL(fileURLWithPath:ordner.path,isDirectory:true)
        XCTAssertEqual(try frisch.resourceValues(forKeys:[.isExcludedFromBackupKey]).isExcludedFromBackup, true, "R12-BACKUP-BEFORE-WRITE")
        #endif
        let bytes = try Data(contentsOf:ort)
        let falsch = ordner.appendingPathComponent("falsch.json")
        try fm.createDirectory(at:falsch, withIntermediateDirectories:false)
        pruefAnzeige(Umstellungshinweis.lesen(falsch).anzeige, .unklar, "R12-READPATH-TYPE")
        let link = ordner.appendingPathComponent("link.json")
        try fm.createSymbolicLink(at:link, withDestinationURL:ort)
        pruefAnzeige(Umstellungshinweis.lesen(link).anzeige, .unklar, "R12-READPATH-TYPE")
        XCTAssertEqual(try Data(contentsOf:ort), bytes)
    }

    /// Der Ordner der Ablage lässt kein Schreiben zu (wie bei vollem Speicher). Nichts gilt als gespeichert oder
    /// bestätigt; sobald es wieder geht, holt der nächste Abruf das Schreiben nach, ohne dass sich etwas geändert hat.
    @MainActor
    func testSchreibgeschuetzteAblageWirdBeimNaechstenAbrufNachgeholt() async throws {
        let bindung = "Umstellung-Schreibschutz"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        let fm = FileManager.default
        let ordner = ort.deletingLastPathComponent().path
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o555)], ofItemAtPath: ordner)
        defer { try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: ordner) }
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await n.anmelden()
        pruefAnzeige(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-READONLY-VALID")
        XCTAssertFalse(fm.fileExists(atPath: ort.path), "R12-READONLY-ABSENT")
        n.umstellungVerstanden(a)
        pruefAnzeige(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-READONLY-VALID")
        XCTAssertEqual(n.meldung, "Das ließ sich nicht speichern. Der Hinweis bleibt stehen.", "R12-READONLY-ACK")
        l.antworten = [verlauf, fragen("", feld(a, 2000))]            // weiter geschützt: weiter nichts gespeichert, Hinweis steht
        await n.auffrischen()
        XCTAssertFalse(fm.fileExists(atPath: ort.path))
        pruefAnzeige(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-READONLY-VALID")
        // Kaltstart ohne Netz: Es wurde nie etwas gespeichert, also auch keine Bestätigung. Mit dem nächsten Abruf steht der Hinweis wieder.
        let l2 = UmstellLeitung()
        let kalt = Nova(simuliertMit: l2, testbindung: bindung)
        XCTAssertEqual(kalt.umstellung.anzeige, .keine)
        XCTAssertFalse(Umstellungshinweis.lesen(ort).verstanden)
        l2.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await kalt.anmelden()
        pruefAnzeige(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-READONLY-COLD")
        // Schreiben geht wieder. Derselbe Vermerk noch einmal, nichts hat sich geändert: Trotzdem wird jetzt gespeichert.
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: ordner)
        l.antworten = [verlauf, fragen("", feld(a, 2000))]
        await n.auffrischen()
        pruefAnzeige(Umstellungshinweis.lesen(ort).anzeige, .verfallen(kennung: a, zeit: 2000), "R12-READONLY-RETRY")
        n.umstellungVerstanden(a)
        XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: bindung).umstellung.anzeige, .keine)
        for art in l.arten + l2.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    func testEntfernenNimmtNurDieEineKleineHinweisdatei() throws {
        let fm = FileManager.default
        let name = "Umstellung-Schutz"
        let ort = try Umstellungshinweis.datei(name)
        try? fm.removeItem(at: ort)
        XCTAssertTrue(Umstellungshinweis.entfernen(name), "Nichts da ist auch getrennt")
        var h = Umstellungshinweis()
        h.uebernehmen(vermerk(a, 2000))
        try h.sichern(ort)
        let nachbar = try Umstellungshinweis.datei("Umstellung-Schutz-Nachbar")
        try h.sichern(nachbar)
        XCTAssertTrue(Umstellungshinweis.entfernen(name))
        XCTAssertFalse(fm.fileExists(atPath: ort.path))
        XCTAssertEqual(Umstellungshinweis.lesen(nachbar), h, "Die Datei einer anderen Kopplung bleibt")
        // Ein Ordner, etwas Größeres oder ein Verweis unter diesem Namen ist nicht unser Hinweis und bleibt liegen.
        try fm.createDirectory(at: ort, withIntermediateDirectories: false)
        let innen = ort.appendingPathComponent("fremd.txt")
        try Data("fremd".utf8).write(to: innen)
        XCTAssertFalse(Umstellungshinweis.entfernen(name))
        XCTAssertEqual(try Data(contentsOf: innen), Data("fremd".utf8))
        try fm.removeItem(at: ort)
        try Data(repeating: 32, count: 2_001).write(to: ort)
        XCTAssertFalse(Umstellungshinweis.entfernen(name))
        XCTAssertEqual(try Data(contentsOf: ort).count, 2_001)
        try fm.removeItem(at: ort)
        let ziel = ort.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Umstellung-Schutz-Ziel.txt")
        try Data("fremd".utf8).write(to: ziel)
        try fm.createSymbolicLink(at: ort, withDestinationURL: ziel)
        XCTAssertFalse(Umstellungshinweis.entfernen(name))
        XCTAssertEqual(try Data(contentsOf: ziel), Data("fremd".utf8), "Das Ziel eines Verweises wird nie angefasst")
        XCTAssertNotNil(try? fm.destinationOfSymbolicLink(atPath: ort.path))
        try fm.removeItem(at: ort)
        try fm.removeItem(at: ziel)
        for fremd in ["", "../fremd", "a/b", "a.json", String(repeating: "a", count: 101)] {
            XCTAssertFalse(Umstellungshinweis.entfernen(fremd), fremd)
        }
        try fm.removeItem(at: nachbar)
    }

    /// Gewolltes Trennen entfernt genau die Hinweisdatei dieser Kopplung: keine Aufgaben, keine fremde Kopplung,
    /// und nichts, solange das Trennen selbst noch zurückgehalten wird.
    @MainActor
    func testTrennenEntferntNurDenHinweisDerGetrenntenKopplung() async throws {
        let fm = FileManager.default
        let bindung = "UmstellungTrennen", andere = "UmstellungBleibt"
        try leeren(bindung)
        try leeren(andere)
        let ort = try Umstellungshinweis.datei(bindung), fremd = try Umstellungshinweis.datei(andere)
        var h = Umstellungshinweis()
        h.uebernehmen(vermerk(a, 2000))
        try h.sichern(ort)
        try h.sichern(fremd)
        let aufgaben = try Aufgabenbuch.datei(bindung)
        defer { try? fm.removeItem(at: aufgaben) }
        var buch = Aufgabenbuch()
        let pflanze = Eigenstand(platz: "probe", titel: "Testpflanze", status: "offen", tag: "", uhr: "", version: "eins")
        buch.liste = [pflanze]
        try buch.speichern(aufgaben)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        l.antworten = [nil]
        await n.anmelden()
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.lokalAbhaken(pflanze))
        // Zurückgehalten (ein Haken liegt nur hier): Es wird nicht getrennt und nichts entfernt.
        XCTAssertFalse(n.entkoppeln())
        XCTAssertEqual(Umstellungshinweis.lesen(ort), h)
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        // Ausdrücklich getrennt: nur die eine Datei ist weg.
        XCTAssertTrue(n.entkoppeln(trotzAusstehend: true))
        XCTAssertFalse(fm.fileExists(atPath: ort.path))
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        XCTAssertEqual(Umstellungshinweis.lesen(fremd), h, "Eine andere Kopplung behält ihren Hinweis")
        let danach = try Aufgabenbuch.lesen(aufgaben)
        XCTAssertEqual([danach.ausgang.count, danach.liste.count], [1, 1], "Aufgaben und der offene Haken bleiben liegen")
        XCTAssertFalse(n.entkoppeln() && fm.fileExists(atPath: ort.path))
        XCTAssertEqual(Umstellungshinweis.lesen(fremd), h)
        for art in l.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(andere)
    }

    /// Ein neu gekoppeltes Gerät übernimmt nichts aus einer liegengebliebenen Datei gleichen Namens. Runde 12: Eine
    /// Umstellung, die nach der Uhr dieses iPhones vor dem Koppeln lag, wird trotzdem gezeigt (die Uhr ist nicht
    /// belegt), mit einem Zusatzsatz und ohne zu behaupten, dass hier eine Karte offen war.
    @MainActor
    func testNeuGekoppeltesGeraetBehauptetKeineAlteKarte() async throws {
        let bindung = "Umstellung-Neu"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        var liegengeblieben = Umstellungshinweis()                    // Rest einer früheren Kopplung, unbestätigt
        liegengeblieben.uebernehmen(vermerk(b, 900))
        try liegengeblieben.sichern(ort)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 5000) })
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: b, zeit: 900))
        n.testNeuGekoppelt()                                          // derselbe Schritt wie nach dem richtigen Fertig-Wort
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), Umstellungshinweis(gekoppelt: 5000))
        let roh = try JSONSerialization.jsonObject(with: Data(contentsOf: ort)) as? [String: Any]
        XCTAssertEqual(Set(roh?.keys.map { $0 } ?? []), ["stand", "verstanden", "gekoppelt"])
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]     // Umstellung nach der iPhone-Uhr lange vor dem Koppeln
        await n.anmelden()
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "Die Uhr des iPhones blendet nichts aus")
        XCTAssertTrue(n.umstellung.text.hasSuffix(Umstellungshinweis.vorKopplungSatz))
        XCTAssertTrue(n.umstellung.text.contains("Ob eine offen war, ist nicht bekannt."))
        XCTAssertEqual(Umstellungshinweis.lesen(ort).kennung, a)
        // Offline-Kaltstart der neuen Kopplung: Der unbestätigte Hinweis ist weiter gemerkt.
        let offline = UmstellLeitung()
        let kalt = Nova(simuliertMit: offline, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 9000) })
        XCTAssertEqual(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        offline.antworten = [nil]
        await kalt.anmelden()
        XCTAssertEqual(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        // Eine Umstellung nach dem Koppeln erscheint ohne den Zusatz.
        l.antworten = [verlauf, fragen("", feld(c, 6000))]
        await n.auffrischen()
        XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: c, zeit: 6000))
        XCTAssertFalse(n.umstellung.text.contains(Umstellungshinweis.vorKopplungSatz))
        for art in l.arten + offline.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    func testKopplungszeitMitSpielraumUndStrengerForm() throws {
        // Runde 12: Die Kopplungszeit stammt von der Uhr des iPhones und ist nicht belegt. Sie blendet nie aus;
        // erst 300 s vor dem Koppeln gilt als „nach dieser Uhr davor“ und bringt nur den Zusatzsatz.
        for (zeit, davor) in [(1, true), (4699, true), (4700, true), (4701, false), (5000, false), (9000, false)] {
            var h = Umstellungshinweis(gekoppelt: 5000)
            h.uebernehmen(vermerk(a, zeit))
            XCTAssertEqual(h.anzeige, .verfallen(kennung: a, zeit: zeit), String(zeit))
            XCTAssertEqual(h.vorDerKopplung, davor)
            XCTAssertEqual(h.text.hasSuffix(" " + Umstellungshinweis.vorKopplungSatz), davor, String(zeit))
            XCTAssertFalse(h.verstehen(b))
            XCTAssertTrue(h.verstehen(a), "Bestätigen lässt sich, was zu sehen ist")
            XCTAssertEqual(h.anzeige, .keine)
        }
        var alt = Umstellungshinweis()                                // Kopplung ohne gemerkte Zeit: wie bisher immer zeigen
        alt.uebernehmen(vermerk(a, 1))
        XCTAssertEqual(alt.anzeige, .verfallen(kennung: a, zeit: 1))
        var h = Umstellungshinweis(gekoppelt: 5000)                   // Unprüfbares bleibt auch hier „nicht prüfbar“
        h.uebernehmen(Umstellungsvermerk(zustand: "unklar"))
        XCTAssertEqual(h.anzeige, .unklar)
        let ort = try Umstellungshinweis.datei("Umstellung-Zeit")
        for kaputt in [#"{"stand":1,"verstanden":false,"gekoppelt":0}"#, #"{"stand":1,"verstanden":false,"gekoppelt":-5}"#,
                       #"{"stand":1,"verstanden":false,"gekoppelt":"gestern"}"#, #"{"stand":1,"verstanden":true,"gekoppelt":5000}"#,
                       #"{"stand":1,"verstanden":false,"gekoppelt":1099511627776}"#] {
            try Data(kaputt.utf8).write(to: ort)
            XCTAssertEqual(Umstellungshinweis.lesen(ort).anzeige, .unklar, kaputt)
        }
        try Data(#"{"stand":1,"verstanden":false,"gekoppelt":5000}"#.utf8).write(to: ort)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), Umstellungshinweis(gekoppelt: 5000))
        XCTAssertThrowsError(try Umstellungshinweis(gekoppelt: 0).sichern(ort))
        try FileManager.default.removeItem(at: ort)
    }

    // MARK: Runde 12 · beschädigter eigener Stand, Sichtbarkeit erst nach Authentifizierung, Uhr des iPhones

    /// Inhalte, wie sie nach einem abgebrochenen Schreiben, einem Plattenfehler oder einem fremden Eingriff daliegen können.
    private let beschaedigteInhalte = [
        "", "{", #"{"stand":1,"kennung":"00aa11bb22cc33dd","zeit":2000,"verst"#,
        #"{"stand":1,"kennung":"00aa11bb22cc33dd","zeit":2000,"verstanden":tr"#,
        #"{"stand":2,"kennung":"00aa11bb22cc33dd","zeit":2000,"verstanden":false}"#,
        #"{"stand":1,"verstanden":true}"#, String(repeating: " ", count: 2_001)]

    /// Antworten des Dienstes ohne gültigen Vermerk: Feld fehlt, null, unlesbar, fremde Fassung, falscher Prüfwert.
    private var ohneGueltigenVermerk: [String] {
        ["", #","umstellung":null"#, #","umstellung":{"zustand":"unklar"}"#, #","umstellung":"verfallen""#,
         feld(a, 2000).replacingOccurrences(of: #""fassung":1"#, with: #""fassung":9"#),
         feld(a, 2000).replacingOccurrences(of: #""zeit":2000"#, with: #""zeit":2001"#)]
    }

    private func ablage(_ bindung: String) throws -> [String] {
        let ordner = try Umstellungshinweis.datei(bindung).deletingLastPathComponent().path
        return try FileManager.default.contentsOfDirectory(atPath: ordner).filter { $0.hasPrefix(bindung) }.sorted()
    }

    func testBeschaedigterStandImModellWirdNieLeerUndNieGeschrieben() throws {
        let ort = try Umstellungshinweis.datei("Umstellung-Modell")
        try? FileManager.default.removeItem(at: ort)
        var h = Umstellungshinweis.unlesbar
        XCTAssertTrue(h.beschaedigt)
        XCTAssertEqual(h.anzeige, .unklar)
        XCTAssertNotEqual(h, Umstellungshinweis(), "Beschädigt ist nie dasselbe wie „nichts gewesen“")
        let ohne: [Umstellungsvermerk?] = [nil, Umstellungsvermerk(zustand: "unklar"), nil,
            Umstellungsvermerk(zustand: "verfallen", fassung: 1, kennung: a, zeit: 2000, pruefwert: "falsch"), nil]
        for v in ohne {
            h.uebernehmen(v)
            XCTAssertTrue(h.beschaedigt)
            XCTAssertEqual(h.anzeige, .unklar, "Ein fehlendes oder ungültiges Feld klärt nichts")
            XCTAssertFalse(h.verstehen(a))
            XCTAssertFalse(h.verstanden)
            XCTAssertThrowsError(try h.sichern(ort), "Ein beschädigter Stand wird nie gespeichert")
            XCTAssertFalse(FileManager.default.fileExists(atPath: ort.path))
        }
        XCTAssertEqual(h.titel, "Umstellung nicht prüfbar")
        XCTAssertTrue(h.text.contains("beschädigt"))
        XCTAssertTrue(h.text.contains("Ob ein Hinweis offen oder bestätigt war, lässt sich nicht mehr sagen."))
        for verboten in ["erledigt", "bestätigt ist", "alles in Ordnung", "automatisch", "erneut versuchen", "Wiederholen"] {
            XCTAssertFalse(h.text.contains(verboten), verboten)
        }
        h.uebernehmen(vermerk(a, 2000))                               // der eine Ausweg: gültig und ausdrücklich
        XCTAssertFalse(h.beschaedigt)
        XCTAssertEqual(h.anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertFalse(h.verstanden)
        XCTAssertNil(h.gekoppelt)
        try h.sichern(ort)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), h)
        try FileManager.default.removeItem(at: ort)
    }

    /// Lücke aus Runde 10/11: Ein beschädigter Stand wurde beim nächsten Abruf ohne Feld durch einen leeren ersetzt.
    /// Jetzt bleibt das Original Byte für Byte liegen und „nicht prüfbar“ stehen, auch über den Neustart.
    @MainActor
    func testBeschaedigterStandBleibtBeiFehlendemUndUngueltigemFeld() async throws {
        let bindung = "Umstellung-Beschaedigt"
        let ort = try Umstellungshinweis.datei(bindung)
        for inhalt in beschaedigteInhalte {
            for zusatz in ohneGueltigenVermerk {
                let fall = String(inhalt.prefix(40)) + " · " + String(zusatz.prefix(70))
                try leeren(bindung)
                let original = Data(inhalt.utf8)
                try original.write(to: ort)
                let l = UmstellLeitung()
                let n = Nova(simuliertMit: l, testbindung: bindung)
                XCTAssertEqual(n.umstellung.anzeige, .unklar, fall)
                l.antworten = [anfang, basis, verlauf, fragen("", zusatz)]
                await n.anmelden()
                XCTAssertNotNil(n.basis, fall)
                for wieder in [zusatz, zusatz, ""] {                  // wiederholt, zuletzt ganz ohne Feld
                    l.antworten = [verlauf, fragen("", wieder)]
                    await n.auffrischen()
                    XCTAssertEqual(n.umstellung.anzeige, .unklar, fall)
                    XCTAssertEqual(try Data(contentsOf: ort), original, fall)
                }
                XCTAssertTrue(n.umstellung.beschaedigt, fall)
                XCTAssertEqual(n.umstellungOffen(vordergrund: true)?.titel, "Umstellung nicht prüfbar", fall)
                n.umstellungVerstanden(a)                             // nichts zu bestätigen
                XCTAssertEqual(n.umstellung.anzeige, .unklar, fall)
                XCTAssertEqual(try ablage(bindung), [bindung + ".json"], fall)
                XCTAssertEqual(try Data(contentsOf: ort), original, fall)
                // Neue Instanz auf derselben Datei (der echte Prozessneustart steht weiter unten).
                let kalt = Nova(simuliertMit: UmstellLeitung(), testbindung: bindung)
                XCTAssertEqual(kalt.umstellung.anzeige, .unklar, fall)
                XCTAssertFalse(kalt.umstellung.verstanden, fall)
                XCTAssertNil(kalt.umstellung.kennung, fall)
                for art in l.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
            }
        }
        try leeren(bindung)
    }

    /// Der beschriebene sichere Weg zurück: ein gültiger, ausdrücklicher Vermerk. Er steht danach sichtbar und
    /// unbestätigt da, egal was in der beschädigten Datei gestanden haben mag.
    @MainActor
    func testGueltigerVermerkStelltBeschaedigtenStandSichtbarWiederHer() async throws {
        let bindung = "Umstellung-Wiederherstellung"
        let ort = try Umstellungshinweis.datei(bindung)
        for inhalt in beschaedigteInhalte {
            try leeren(bindung)
            try Data(inhalt.utf8).write(to: ort)
            let l = UmstellLeitung()
            let n = Nova(simuliertMit: l, testbindung: bindung)
            XCTAssertEqual(n.umstellung.anzeige, .unklar)
            l.antworten = [anfang, basis, verlauf, fragen("", feld(b, 1500))]      // auch ein zurückgespielter älterer ist sichtbar
            await n.anmelden()
            XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: b, zeit: 1500), inhalt)
            XCTAssertEqual(n.umstellungOffen(vordergrund: true)?.anzeige, .verfallen(kennung: b, zeit: 1500))
            XCTAssertEqual(Umstellungshinweis.lesen(ort).anzeige, .verfallen(kennung: b, zeit: 1500))
            XCTAssertFalse(Umstellungshinweis.lesen(ort).verstanden)
            XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: bindung).umstellung.anzeige, .verfallen(kennung: b, zeit: 1500))
            l.antworten = [verlauf, fragen("", feld(a, 2000))]        // der neuere ersetzt ihn, wieder unbestätigt
            await n.auffrischen()
            XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
            l.antworten = [verlauf, fragen("", feld(b, 1500))]        // der ältere kommt nicht zurück
            await n.auffrischen()
            XCTAssertEqual(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
            n.umstellungVerstanden(a)
            XCTAssertEqual(n.umstellung.anzeige, .keine)
            let kalt = Nova(simuliertMit: UmstellLeitung(), testbindung: bindung)
            XCTAssertEqual(kalt.umstellung.anzeige, .keine)
            XCTAssertTrue(kalt.umstellung.verstanden)
            for art in l.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        }
        try leeren(bindung)
    }

    /// Das Schreiben der Wiederherstellung scheitert (wie bei vollem Speicher oder Abbruch): Das beschädigte Original
    /// bleibt liegen, nach dem Neustart steht wieder „nicht prüfbar“, nichts gilt als bestätigt.
    @MainActor
    func testUnterbrocheneSpeicherungLaesstBeschaedigtesOriginalLiegen() async throws {
        let bindung = "Umstellung-Unterbrochen"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        let fm = FileManager.default
        let ordner = ort.deletingLastPathComponent().path
        // So sähe ein mitten im Schreiben abgebrochener Stand aus, wäre das Schreiben nicht unteilbar.
        let original = Data(#"{"stand":1,"kennung":"00aa11bb22cc33dd","zeit":2000,"verstanden":tr"#.utf8)
        try original.write(to: ort)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o555)], ofItemAtPath: ordner)
        defer { try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: ordner) }
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await n.anmelden()
        pruefAnzeige(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-CORRUPT-VALID")
        XCTAssertEqual(try Data(contentsOf: ort), original, "Das Schreiben scheiterte, das Original liegt unverändert da")
        n.umstellungVerstanden(a)
        pruefAnzeige(n.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000), "R12-CORRUPT-ACK")
        XCTAssertEqual(n.meldung, Nova.umstellungNichtGespeichert, "R12-CORRUPT-ACK")
        XCTAssertEqual(try Data(contentsOf: ort), original)
        // Neustart bei weiter gesperrter Ablage, der Dienst meldet nichts: „nicht prüfbar“, nie „nichts gewesen“.
        let l2 = UmstellLeitung()
        let kalt = Nova(simuliertMit: l2, testbindung: bindung)
        pruefAnzeige(kalt.umstellung.anzeige, .unklar, "R12-CORRUPT-COLD")
        l2.antworten = [anfang, basis, verlauf, fragen()]
        await kalt.anmelden()
        pruefAnzeige(kalt.umstellung.anzeige, .unklar, "R12-CORRUPT-COLD")
        // Schreiben geht wieder. Ohne gültigen Vermerk wird trotzdem nichts geschrieben.
        try fm.setAttributes([.posixPermissions: NSNumber(value: 0o755)], ofItemAtPath: ordner)
        l2.antworten = [verlauf, fragen("", #","umstellung":{"zustand":"unklar"}"#)]
        await kalt.auffrischen()
        l2.antworten = [verlauf, fragen()]
        await kalt.auffrischen()
        pruefAnzeige(kalt.umstellung.anzeige, .unklar, "R12-CORRUPT-COLD")
        XCTAssertEqual(try Data(contentsOf: ort), original)
        XCTAssertEqual(try ablage(bindung), [bindung + ".json"], "Kein halber oder zusätzlicher Stand in der Ablage")
        // Mit dem gültigen Vermerk gelingt die Wiederherstellung, sichtbar und unbestätigt.
        l2.antworten = [verlauf, fragen("", feld(a, 2000))]
        await kalt.auffrischen()
        XCTAssertEqual(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        pruefAnzeige(Umstellungshinweis.lesen(ort).anzeige, .verfallen(kennung: a, zeit: 2000), "R12-CORRUPT-RETRY")
        XCTAssertFalse(Umstellungshinweis.lesen(ort).verstanden)
        // Die erste Instanz hatte den gültigen Stand nur im Speicher: Sie holt das Schreiben beim nächsten Abruf nach.
        try original.write(to: ort)
        l.antworten = [verlauf, fragen()]
        await n.auffrischen()
        pruefAnzeige(Umstellungshinweis.lesen(ort).anzeige, .verfallen(kennung: a, zeit: 2000), "R12-CORRUPT-RETRY")
        XCTAssertFalse(Umstellungshinweis.lesen(ort).verstanden)
        for art in l.arten + l2.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    /// Ein bestätigter Hinweis bleibt bestätigt, wenn der Dienst denselben oder einen älteren Vermerk wiederholt, und
    /// die Datei wird dabei nicht neu geschrieben. Ist die Datei danach beschädigt, gilt die Bestätigung nicht mehr.
    @MainActor
    func testBestaetigterHinweisBeiAeltererUndWiederholterMeldung() async throws {
        let bindung = "Umstellung-Replay"
        try leeren(bindung)
        let ort = try Umstellungshinweis.datei(bindung)
        var h = Umstellungshinweis()
        h.uebernehmen(vermerk(a, 2000))
        XCTAssertTrue(h.verstehen(a))
        try h.sichern(ort)
        let bestaetigt = try Data(contentsOf: ort)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await n.anmelden()
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        for zusatz in [feld(a, 2000), feld(b, 1500), feld(b, 2000), "", #","umstellung":null"#, feld(a, 2000)] {
            l.antworten = [verlauf, fragen("", zusatz)]
            await n.auffrischen()
            XCTAssertEqual(n.umstellung.anzeige, .keine, zusatz)
            XCTAssertNil(n.umstellungOffen(vordergrund: true), zusatz)
            XCTAssertEqual(try Data(contentsOf: ort), bestaetigt, "Nichts wird neu geschrieben: " + zusatz)
        }
        // Widerspruch oder Unlesbares: sichtbar „nicht prüfbar“, der gemerkte bestätigte Stand bleibt.
        for zusatz in [feld(a, 1500), feld(a, 2500), #","umstellung":{"zustand":"unklar"}"#,
                       feld(c, 3000).replacingOccurrences(of: #""fassung":1"#, with: #""fassung":9"#)] {
            l.antworten = [verlauf, fragen("", zusatz)]
            await n.auffrischen()
            XCTAssertEqual(n.umstellung.anzeige, .unklar, zusatz)
            XCTAssertEqual(Umstellungshinweis.lesen(ort), h, zusatz)
            l.antworten = [verlauf, fragen()]
            await n.auffrischen()
            XCTAssertEqual(n.umstellung.anzeige, .keine, zusatz)
            XCTAssertEqual(Umstellungshinweis.lesen(ort), h, zusatz)
        }
        XCTAssertEqual(Nova(simuliertMit: UmstellLeitung(), testbindung: bindung).umstellung, h)
        // Die Datei wird beschädigt (abgeschnitten). Derselbe Vermerk noch einmal: sichtbar, nicht still „bestätigt“.
        try bestaetigt.prefix(bestaetigt.count - 3).write(to: ort)
        let l2 = UmstellLeitung()
        let kalt = Nova(simuliertMit: l2, testbindung: bindung)
        XCTAssertEqual(kalt.umstellung.anzeige, .unklar)
        l2.antworten = [anfang, basis, verlauf, fragen("", feld(a, 2000))]
        await kalt.anmelden()
        XCTAssertEqual(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertFalse(Umstellungshinweis.lesen(ort).verstanden)
        for art in l.arten + l2.arten { XCTAssertTrue(erlaubteArten.contains(art), art) }
        try leeren(bindung)
    }

    /// Lücke aus Runde 10/11: Die Karte stand nur im Gespräch. Die Wurzel zeigt beim gesperrten Offline-Start die
    /// Anmeldung und erst nach Face ID die lokalen Aufgaben. Hier wird genau dieser Weg am Modell der Wurzel geprüft:
    /// vor der Authentifizierung, bei gescheiterter Gesichtsprüfung, im Hintergrund und nach dem Sperren nichts.
    @MainActor
    func testWurzelwegZeigtHinweisErstNachLokalerOeffnung() async throws {
        let bindung = "Umstellung-Wurzel"
        try leeren(bindung)
        let fm = FileManager.default
        let ort = try Umstellungshinweis.datei(bindung), aufgaben = try Aufgabenbuch.datei(bindung)
        defer { try? fm.removeItem(at: aufgaben) }
        var h = Umstellungshinweis()
        h.uebernehmen(vermerk(a, 2000))
        try h.sichern(ort)
        var buch = Aufgabenbuch()
        let pflanze = Eigenstand(platz: "probe", titel: "Testpflanze", status: "offen", tag: "", uhr: "", version: "eins")
        buch.liste = [pflanze]
        try buch.speichern(aufgaben)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung)
        // Gesperrter Start: Anmeldung, kein Hinweis, nichts bestätigbar.
        XCTAssertEqual(n.wurzelweg, .anmelden)
        XCTAssertNil(n.umstellungOffen(vordergrund: true))
        l.antworten = [nil]
        await n.anmelden()
        XCTAssertEqual(n.stand, .nichtErreichbar)
        XCTAssertEqual(n.wurzelweg, .anmelden)
        XCTAssertNil(n.umstellungOffen(vordergrund: true))
        n.umstellungVerstanden(a)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), h, "Vor der Authentifizierung wird nichts bestätigt")
        // Die Gesichtsprüfung scheitert: weiter gesperrt.
        n.testPruefen = { _ in false }
        await n.lokalOeffnen()
        XCTAssertEqual(n.wurzelweg, .anmelden)
        XCTAssertNil(n.umstellungOffen(vordergrund: true))
        // Sie gelingt: lokale Aufgaben mit Hinweis; die Aufgaben sind vollständig da.
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertEqual(n.wurzelweg, .lokaleAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertEqual(n.umstellungOffen(vordergrund: true)?.anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertNil(n.umstellungOffen(vordergrund: false), "Nicht im Vordergrund: nichts")
        XCTAssertEqual(n.buch?.liste, [pflanze])
        // Hintergrund: Die Wurzel sperrt. Danach ist wieder nichts zu sehen und nichts zu bestätigen.
        n.sperren(beimNaechstenOeffnen: true)
        XCTAssertEqual(n.wurzelweg, .anmelden)
        XCTAssertNil(n.umstellungOffen(vordergrund: true))
        n.umstellungVerstanden(a)
        XCTAssertEqual(Umstellungshinweis.lesen(ort), h)
        // Erneut lokal geöffnet: Der Hinweis steht noch. „Verstanden“ sendet nichts und lässt die Aufgaben stehen.
        try await lokalOeffnen(n, l, bindung)
        XCTAssertEqual(n.umstellungOffen(vordergrund: true)?.anzeige, .verfallen(kennung: a, zeit: 2000))
        let gesendet = l.nachrichten.count
        n.umstellungVerstanden(b)
        XCTAssertNotNil(n.umstellungOffen(vordergrund: true))
        n.umstellungVerstanden(a)
        XCTAssertNil(n.umstellungOffen(vordergrund: true))
        XCTAssertEqual(n.wurzelweg, .lokaleAufgaben)
        XCTAssertEqual(n.buch?.liste, [pflanze])
        XCTAssertEqual(l.nachrichten.count, gesendet, "Kein Netz, kein Wiederholen")
        XCTAssertTrue(Umstellungshinweis.lesen(ort).verstanden)
        XCTAssertTrue(l.arten.allSatisfy { $0 == "basis_anfrage" }, "Hinaus ging nur der gescheiterte Anmeldeversuch")
        n.sperren()
        // Beschädigter Stand: nach der Öffnung sichtbar „nicht prüfbar“, ohne Bestätigung; davor nichts.
        try Data("{".utf8).write(to: ort)
        let l2 = UmstellLeitung()
        let kaputt = Nova(simuliertMit: l2, testbindung: bindung)
        XCTAssertNil(kaputt.umstellungOffen(vordergrund: true))
        try await lokalOeffnen(kaputt, l2, bindung)
        XCTAssertEqual(kaputt.umstellungOffen(vordergrund: true)?.anzeige, .unklar)
        kaputt.umstellungVerstanden(a)
        XCTAssertEqual(kaputt.umstellungOffen(vordergrund: true)?.anzeige, .unklar)
        XCTAssertEqual(try Data(contentsOf: ort), Data("{".utf8))
        kaputt.sperren()
        // Angemeldet führt die Wurzel ins Gespräch; dort steht er wie bisher. Nach dem Sperren nicht mehr.
        try h.sichern(ort)
        let l3 = UmstellLeitung()
        let online = Nova(simuliertMit: l3, testbindung: bindung)
        l3.antworten = [anfang, basis, verlauf, fragen()]
        await online.anmelden()
        XCTAssertEqual(online.wurzelweg, .gespraech)
        XCTAssertEqual(online.umstellungOffen(vordergrund: true)?.anzeige, .verfallen(kennung: a, zeit: 2000))
        XCTAssertNil(online.umstellungOffen(vordergrund: false))
        online.sperren(beimNaechstenOeffnen: true)
        XCTAssertEqual(online.wurzelweg, .anmelden)
        XCTAssertNil(online.umstellungOffen(vordergrund: true))
        // Ohne Kopplung: Gespräch mit dem Satz zum Verbinden, nie ein Hinweis.
        let frei = Nova(simuliertMit: UmstellLeitung(), verbunden: false, testbindung: bindung)
        XCTAssertEqual(frei.wurzelweg, .gespraech)
        XCTAssertNil(frei.umstellungOffen(vordergrund: true))
        try leeren(bindung)
    }

    /// Die Uhr des iPhones ging beim Koppeln weit vor. Eine Umstellung danach sieht dann aus wie „vor dem Koppeln“.
    /// Sie wird trotzdem gezeigt und lässt sich bestätigen; nichts wird nach einer unbelegten Uhr ausgeblendet.
    @MainActor
    func testFalscheIPhoneUhrUnterdruecktKeinenUnbestaetigtenHinweis() async throws {
        let bindung = "Umstellung-Uhr"
        try leeren(bindung)
        let l = UmstellLeitung()
        let n = Nova(simuliertMit: l, testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 1_900_000_000) })
        n.testNeuGekoppelt()
        l.antworten = [anfang, basis, verlauf, fragen("", feld(a, 1_798_106_040))]
        await n.anmelden()
        XCTAssertTrue(n.umstellung.vorDerKopplung)
        XCTAssertEqual(n.umstellungOffen(vordergrund: true)?.anzeige, .verfallen(kennung: a, zeit: 1_798_106_040))
        let kalt = Nova(simuliertMit: UmstellLeitung(), testbindung: bindung, raumUhr: { Date(timeIntervalSince1970: 1_000) })
        XCTAssertEqual(kalt.umstellung.anzeige, .verfallen(kennung: a, zeit: 1_798_106_040))
        n.umstellungVerstanden(a)
        XCTAssertEqual(n.umstellung.anzeige, .keine)
        XCTAssertTrue(Umstellungshinweis.lesen(try Umstellungshinweis.datei(bindung)).verstanden)
        try leeren(bindung)
    }

}
#endif
