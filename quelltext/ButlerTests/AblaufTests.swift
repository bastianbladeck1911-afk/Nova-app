import XCTest
@testable import Butler

#if APP_TESTS && targetEnvironment(simulator)
private final class TestLeitung: Verbindung {
    var antworten: [String?] = []
    private(set) var nachrichten: [Nachricht] = []
    var waehrendVersand: (@MainActor () async -> Void)?

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        nachrichten.append(nachricht)
        if let ablauf = waehrendVersand {
            waehrendVersand = nil
            await ablauf()
        }
        guard !antworten.isEmpty, let text = antworten.removeFirst() else {
            throw URLError(.notConnectedToInternet)
        }
        // Ausschließlich für die Testleitung die jeweils aktuelle Rückfrage spiegeln.
        if text.contains("ECHO_PROBE") {
            let frage = try JSONDecoder().decode(Koerper<TagesblickSenden>.self, from: Data(nachricht.koerper.utf8))
            return Data(text.replacingOccurrences(of: "ECHO_PROBE", with: frage.inhalt.probe).utf8)
        }
        if text.contains("ECHO_CHAT") {
            let frage = try JSONDecoder().decode(Koerper<ChatSenden>.self, from: Data(nachricht.koerper.utf8))
            return Data(text.replacingOccurrences(of: "ECHO_CHAT", with: frage.inhalt.vorgang ?? "").utf8)
        }
        return Data(text.utf8)
    }
}

final class AblaufTests: XCTestCase {
    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    // Runde 3 · Browser-Fernbedienung: Freier Text in ein Feld der Seite ist abgeschaltet.
    // Alle Zeichenfolgen sind erfunden. Der Schutz hängt nicht am Aussehen des Textes, deshalb auch harmlose Proben.
    static let erfundeneTexte = ["SYNTHETISCH-Kennwort-0000", "nur ein wort", "123456", "Erfundener Satz mit Leerzeichen.", "x"]

    @MainActor
    func testFernbedienungTipptKeinenText() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        let vorher = leitung.nachrichten.count
        // Jeder frühere und jeder denkbare Textweg: keine Nachricht, auch nicht die frühere Feldprüfung.
        for art in ["feldtext", "feld_pruefen", "text", "tippe", "anmelden", "browser_anmelden", "autofill", ""] {
            for text in Self.erfundeneTexte + [""] {
                leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{}}"#]
                let ok = await app.browserEingabe(art, text: text)
                XCTAssertFalse(ok, art)
            }
        }
        // Erlaubte Arten tragen keinen Text mit, auch nicht als Beifang.
        for art in ["klick", "taste", "scroll", "tab_vor", "tab_zu"] {
            for text in Self.erfundeneTexte {
                leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{}}"#]
                let ok = await app.browserEingabe(art, text: text, taste: art == "taste" ? "Enter" : "")
                XCTAssertFalse(ok, art)
            }
        }
        XCTAssertEqual(leitung.nachrichten.count, vorher, "Ein Textweg hat gesendet")
        for nachricht in leitung.nachrichten {
            for text in Self.erfundeneTexte where text.count > 3 {
                XCTAssertFalse(nachricht.koerper.contains(text))
            }
        }
    }

    @MainActor
    func testFernbedienungBehaeltBedienung() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        let gut = #"{"ok":true,"grund":"ok","daten":{}}"#
        var zahl = leitung.nachrichten.count
        func geht(_ was: String, x: Int = 0, y: Int = 0, text: String = "", taste: String = "") async throws {
            leitung.antworten = [gut]
            let ok = await app.browserEingabe(was, x: x, y: y, text: text, taste: taste)
            XCTAssertTrue(ok, was)
            zahl += 1
            XCTAssertEqual(leitung.nachrichten.count, zahl, "Genau eine Nachricht je Eingabe, keine Vorprüfung")
            let k = try JSONDecoder().decode(Koerper<BrowserEingabe>.self, from: Data(leitung.nachrichten.last!.koerper.utf8))
            XCTAssertEqual(k.inhalt.was, was)
            XCTAssertEqual(k.inhalt.text, text)
            XCTAssertEqual(k.schluessel, .geraet)
        }
        try await geht("klick", x: 500, y: 250)
        try await geht("scroll", y: 750)
        try await geht("taste", taste: "Enter")
        try await geht("taste", taste: "Backspace")
        try await geht("tab_vor", x: 1)
        try await geht("tab_zu", x: 1)
        try await geht("gehe", text: "GitHub")
        try await geht("tab_neu", text: "wetter morgen")
        // Zugangsteil in einer Adresse und Steuerzeichen verlassen das iPhone nicht.
        for ziel in ["https://name:SYNTHETISCH@beispiel.invalid/", "name@beispiel.invalid", "zeile\numbruch", String(repeating: "a", count: 301)] {
            leitung.antworten = [gut]
            let ok = await app.browserEingabe("gehe", text: ziel)
            XCTAssertFalse(ok)
        }
        // Andere Tasten als die sechs festen gibt es nicht: kein Zeichen lässt sich über „taste“ schicken.
        for taste in ["a", "A", "1", "Space", "F5", "v", ""] {
            leitung.antworten = [gut]
            let ok = await app.browserEingabe("taste", taste: taste)
            XCTAssertFalse(ok, taste)
        }
        XCTAssertEqual(leitung.nachrichten.count, zahl)
    }

    func testFernbedienungSagtWarum() {
        XCTAssertEqual(BrowserSchutz.arten, ["klick", "taste", "scroll", "gehe", "tab_neu", "tab_vor", "tab_zu"])
        XCTAssertFalse(BrowserSchutz.erlaubt("feldtext", text: "Probe"))
        XCTAssertFalse(BrowserSchutz.erlaubt("feld_pruefen", text: ""))
        // Verständlicher Hinweis: was abgeschaltet ist, warum, und welcher Weg bleibt. Ohne Fachwörter.
        XCTAssertTrue(BrowserSchutz.textAus.contains("abgeschaltet"))
        XCTAssertTrue(BrowserSchutz.textAus.contains("Kennwort"))
        XCTAssertTrue(BrowserSchutz.textWeg.contains("Leiste"))
        XCTAssertTrue(BrowserSchutz.textWeg.contains("direkt am Nova-Server"))
        XCTAssertTrue(BrowserSchutz.leisteHinweis.contains("keine Zugangsdaten"))
        for satz in [BrowserSchutz.textAus, BrowserSchutz.textWeg, BrowserSchutz.leisteHinweis] {
            for wort in ["Regex", "feldtext", "Brücke", "Vertrag", "Mini-PC", "Jarvis"] {
                XCTAssertFalse(satz.contains(wort), wort)
            }
        }
    }

    // Runde 3 · Zustellkennung für Mitteilungen beim Trennen und beim abgewiesenen Gerät.
    @MainActor
    func testTrennenMeldetMitteilungenAb() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        var beiIOS = 0
        app.nachTrennen = { beiIOS += 1 }
        XCTAssertTrue(app.mitteilungenMoeglich)
        let vorher = leitung.nachrichten.count
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{}}"#]
        let getrennt = await app.trennen()
        XCTAssertTrue(getrennt)
        XCTAssertEqual(leitung.nachrichten.count, vorher + 1, "Genau eine Nachricht: die Abmeldung")
        let k = try JSONDecoder().decode(Koerper<Leer>.self, from: Data(leitung.nachrichten.last!.koerper.utf8))
        XCTAssertEqual(k.art, .pushAbmelden)
        XCTAssertEqual(k.schluessel, .geraet, "Abmelden verlangt keine Freigabe und umgeht keine")
        XCTAssertEqual(leitung.nachrichten.last!.koerper.contains("kennung"), false, "Die Abmeldung trägt keine Kennung")
        XCTAssertFalse(app.gekoppelt)
        XCTAssertFalse(app.mitteilungenMoeglich)
        XCTAssertEqual(app.stand, .nichtGekoppelt)
        XCTAssertEqual(beiIOS, 1, "Abmeldung bei iOS genau einmal")
        XCTAssertNil(app.meldung)
        // Danach sendet nichts mehr, auch keine neue Anmeldung der Kennung.
        await app.pushAnmelden("Probe")
        let nochmal = await app.pushAbmelden()
        XCTAssertFalse(nochmal)
        XCTAssertEqual(leitung.nachrichten.count, vorher + 1)
    }

    @MainActor
    func testTrennenOhneServerBleibtEhrlich() async {
        for antwort in [nil, #"{"ok":false,"grund":"geraet_gesperrt"}"#, #"{"ok":false,"grund":"stoerung"}"#, "{"] as [String?] {
            let leitung = TestLeitung()
            let app = Nova(simuliertMit: leitung)
            var beiIOS = 0
            app.nachTrennen = { beiIOS += 1 }
            leitung.antworten = [antwort]
            let getrennt = await app.trennen()
            // Der Nutzer behält die Entscheidung: Es wird getrennt, und der Satz sagt, was offen blieb.
            XCTAssertTrue(getrennt)
            XCTAssertFalse(app.gekoppelt)
            XCTAssertEqual(beiIOS, 1, "Die Abmeldung bei iOS hängt nicht am Server")
            XCTAssertEqual(app.meldung, Nova.trennenOhneAbmeldung)
            XCTAssertTrue(app.meldung?.contains("nicht bestätigt") == true)
            XCTAssertTrue(app.meldung?.contains("Deine Geräte") == true)
            XCTAssertEqual(leitung.nachrichten.count, 1)
        }
    }

    @MainActor
    func testAbgewiesenesGeraetHoltKeineKennung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        XCTAssertTrue(app.mitteilungenMoeglich)
        leitung.antworten = [#"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await app.auffrischen()
        XCTAssertEqual(app.stand, .abgelehnt(.geraetGesperrt))
        XCTAssertTrue(app.gekoppelt)
        XCTAssertFalse(app.mitteilungenMoeglich, "Ein gesperrtes Gerät meldet sich bei iOS ab")
        // Fällt danach nur das Netz aus, bleibt es dabei: „nicht erreichbar“ hebt die Abweisung nicht auf.
        leitung.antworten = [nil]
        _ = await app.kontenHolen()
        XCTAssertEqual(app.stand, .nichtErreichbar)
        XCTAssertTrue(app.abgewiesen)
        XCTAssertFalse(app.mitteilungenMoeglich)
        let vorher = leitung.nachrichten.count
        await app.pushAnmelden("Probe")
        XCTAssertEqual(leitung.nachrichten.count, vorher, "Ein abgewiesenes Gerät meldet keine Kennung an")
        // Erst eine bestätigte Antwort des Nova-Servers hebt sie auf.
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"konten":[],"prueft":false}}"#]
        let konten = await app.kontenHolen()
        XCTAssertNotNil(konten)
        XCTAssertFalse(app.abgewiesen)
        XCTAssertTrue(app.mitteilungenMoeglich)
        let frei = Nova(simuliertMit: TestLeitung(), verbunden: false)
        XCTAssertFalse(frei.mitteilungenMoeglich)
    }

    @MainActor
    func testTrennwarnungKommtVorDerAbmeldung() async throws {
        let l = TestLeitung()
        let id = "Abmeldeprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at:datei) }
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let n = Nova(simuliertMit:l,testbindung:id)
        var beiIOS = 0
        n.nachTrennen = { beiIOS += 1 }
        l.antworten = [nil]
        await n.anmelden()
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.lokalAbhaken(a))
        let vorher = l.nachrichten.count
        l.antworten = [#"{"ok":true,"grund":"ok","daten":{}}"#]
        let getrennt = await n.trennen()
        // Liegt noch ein Haken nur auf dem iPhone, wird weder abgemeldet noch getrennt.
        XCTAssertFalse(getrennt)
        XCTAssertTrue(n.gekoppelt)
        XCTAssertEqual(l.nachrichten.count, vorher)
        XCTAssertEqual(beiIOS, 0)
        XCTAssertTrue(n.meldung?.contains("nur auf diesem iPhone") == true)
        let trotzdem = await n.trennen(trotzAusstehend: true)
        XCTAssertTrue(trotzdem)
        XCTAssertEqual(l.nachrichten.count, vorher + 1)
        XCTAssertEqual(beiIOS, 1)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count, 1, "Der Haken bleibt auf dem iPhone")
    }

    // Runde 5 · Alltag: „Blumen gießen ist erledigt“ über den Weg, den die App wirklich nimmt
    // (Aufgabenbuch auf dem iPhone, danach Belegweg zum Nova-Server). Alle Daten sind erfunden.
    private func abhakBuch(_ titel: String...) -> Aufgabenbuch {
        var b = Aufgabenbuch()
        b.liste = titel.enumerated().map {
            Eigenstand(platz:"platz\($0.offset)",titel:$0.element,status:"offen",tag:"",uhr:"",version:"eins")
        }
        return b
    }
    private var abhakZeit: Date { ISO8601DateFormatter().date(from:"2026-12-20T10:00:00Z")! }
    private func abhakStand(_ b: Aufgabenbuch) -> [String:String] {
        Dictionary(uniqueKeysWithValues: b.liste.map { ($0.titel,$0.status) })
    }

    func testAbhakenGenauEinmal() async throws {
        var b = abhakBuch("Blumen gießen","Blumenwiese mähen")
        let erste = try XCTUnwrap(b.bearbeiten("Blumen gießen ist erledigt.",jetzt:abhakZeit))
        XCTAssertTrue(erste.contains("Blumen gießen lokal erledigt"))
        XCTAssertEqual(abhakStand(b),["Blumen gießen":"fertig","Blumenwiese mähen":"offen"])
        XCTAssertEqual(b.ausgang.count,1)
        let nummer = b.ausgang[0].nummer
        // Jede Wiederholung, in jeder Form und in jeder Phase: kein zweiter Datensatz, keine neue Nummer.
        for phase in ["lokal","versucht","konflikt"] {
            b.ausgang[0].phase = phase
            let vorher = b
            for satz in ["Blumen gießen ist erledigt","Blumen gießen abhaken","Hake Blumen gießen ab",
                         "Blumen gießen erledigt","Nova, Blumen gießen ist erledigt"] {
                let s = try XCTUnwrap(b.bearbeiten(satz,jetzt:abhakZeit),satz)
                XCTAssertTrue(s.contains("erledigt"),phase + " · " + satz + " · " + s)
                XCTAssertFalse(s.contains("Klärung"),phase + " · " + satz + " · " + s)
                XCTAssertEqual(b.ausgang,vorher.ausgang,phase + " · " + satz)
                XCTAssertEqual(b.liste,vorher.liste,phase + " · " + satz)
                XCTAssertEqual(b.ausgang[0].nummer,nummer)
                // Die Statusfrage danach meint dieselbe Aufgabe.
                XCTAssertTrue((b.bearbeiten("Abgehakt?",jetzt:abhakZeit) ?? "").contains("Blumen gießen"),phase + " · " + satz)
            }
        }
    }

    func testAbhakenAlltagsformen() async throws {
        for satz in ["Blumen gießen ist erledigt","Blumen gießen ist erledigt!","Blumen gießen ist jetzt erledigt",
                     "Blumen gießen erledigt","Blumen gießen ist abgehakt","Blumen gießen ist fertig",
                     "Nova, Blumen gießen ist erledigt","Hey Nova, Blumen gießen ist erledigt",
                     "Bitte Blumen gießen abhaken","Blumen gießen abhaken bitte","Blumen gießen bitte abhaken",
                     "Kannst du Blumen gießen abhaken","Kannst du bitte Blumen gießen abhaken?",
                     "Blumen gießen kannst du abhaken","Hak bitte Blumen gießen ab","Die Blumen sind erledigt",
                     "blumen giessen ist erledigt","Blumen gießen habe ich erledigt"] {
            var b = abhakBuch("Blumen gießen","Sandwich")
            let s = b.bearbeiten(satz,jetzt:abhakZeit)
            XCTAssertEqual(abhakStand(b),["Blumen gießen":"fertig","Sandwich":"offen"],satz + " · " + (s ?? "nil"))
            XCTAssertEqual(b.ausgang.count,1,satz)
            XCTAssertEqual(s,"Blumen gießen lokal erledigt.",satz)
        }
    }

    func testAbhakenFrageUndVerneinungSchreibenNicht() async throws {
        for satz in ["Blumen gießen ist erledigt?","Sandwich und Blumen gießen sind erledigt?",
                     "Sandwich und Blumen gießen nicht abhaken","Blumen gießen und Sandwich bitte nicht abhaken",
                     "Sandwich und Blumen gießen im Kalender abhaken","Blumen gießen nicht abhaken",
                     "Bitte Sandwich und Blumen gießen in Apple-Erinnerungen abhaken",
                     "Sandwich ohne Blumen gießen abhaken","Blumen gießen ist erledigt, oder?",
                     "Blumen gießen ist nicht erledigt","Sandwich und Blumen gießen ist noch nicht erledigt",
                     "Blumen gießen erledigt?","Falls Sandwich und Blumen gießen erledigt"] {
            var b = abhakBuch("Blumen gießen","Sandwich")
            let vorher = b
            let s = b.bearbeiten(satz,jetzt:abhakZeit)
            XCTAssertEqual(b.liste,vorher.liste,satz + " · " + (s ?? "nil"))
            XCTAssertTrue(b.ausgang.isEmpty,satz)
            XCTAssertFalse((s ?? "").contains("lokal erledigt"),satz)
        }
        // Die ehrliche Antwort auf die Frage ist der Stand, keine Änderung.
        var b = abhakBuch("Blumen gießen")
        XCTAssertEqual(b.bearbeiten("Blumen gießen ist erledigt?",jetzt:abhakZeit),
                       "Blumen gießen ist hier nicht erledigt. Ich habe nichts geändert.")
        XCTAssertNotNil(b.bearbeiten("Blumen gießen ist erledigt",jetzt:abhakZeit))
        XCTAssertTrue((b.bearbeiten("Blumen gießen ist erledigt?",jetzt:abhakZeit) ?? "").contains("ist lokal erledigt"))
        XCTAssertEqual(b.ausgang.count,1)
        // Ein Titel, der selbst ein Vorsichtswort trägt, bleibt abhakbar.
        var c = abhakBuch("Nicht vergessen Müll","Kalender aufhängen")
        XCTAssertEqual(c.bearbeiten("Nicht vergessen Müll ist erledigt",jetzt:abhakZeit),"Nicht vergessen Müll lokal erledigt.")
        XCTAssertEqual(c.bearbeiten("Bitte Kalender aufhängen abhaken",jetzt:abhakZeit),"Kalender aufhängen lokal erledigt.")
        XCTAssertEqual(c.ausgang.count,2)
        // Die höfliche Frageform ist eine Bitte, die reine Frage nicht.
        var d = abhakBuch("Blumen gießen","Sandwich")
        XCTAssertEqual(d.bearbeiten("Blumen gießen abhaken?",jetzt:abhakZeit),"Blumen gießen ist hier nicht erledigt. Ich habe nichts geändert.")
        XCTAssertTrue(d.ausgang.isEmpty)
        XCTAssertEqual(d.bearbeiten("Könntest du Sandwich abhaken?",jetzt:abhakZeit),"Sandwich lokal erledigt.")
        XCTAssertEqual(d.ausgang.count,1)
    }

    func testAbhakenFremdeSaetzeBleibenBeimChat() async throws {
        // Ohne passende eigene Aufgabe fängt die kurze Form nichts ab: Der Satz geht wie bisher an den Chat.
        var b = abhakBuch("Blumen gießen")
        let vorher = b
        for satz in ["Alles erledigt","Das hat sich erledigt","Hast du das erledigt?","Die Steuer habe ich erledigt",
                     "Was ist die Hauptstadt von Italien?","Ist Blumen gießen erledigt?"] {
            XCTAssertNil(b.bearbeiten(satz,jetzt:abhakZeit),satz)
            XCTAssertEqual(b,vorher,satz)
        }
    }

    func testAbhakenRueckfrage() async throws {
        func frisch() throws -> Aufgabenbuch {
            var b = abhakBuch("Blumen gießen","Blumen kaufen","Sandwich")
            let frage = try XCTUnwrap(b.bearbeiten("Blumen ist erledigt",jetzt:abhakZeit))
            XCTAssertEqual(frage.filter { $0 == "?" }.count,1)
            XCTAssertTrue(frage.contains("Blumen gießen") && frage.contains("Blumen kaufen"))
            XCTAssertTrue(frage.contains("nichts geändert"),frage)
            XCTAssertFalse(frage.contains("Sandwich"))
            XCTAssertTrue(b.ausgang.isEmpty)
            XCTAssertEqual(Set(b.liste.map(\.status)),["offen"])
            // Eine Statusfrage dazwischen ändert nichts und verbraucht die Auswahl nicht.
            let status = try XCTUnwrap(b.bearbeiten("Abgehakt?",jetzt:abhakZeit))
            XCTAssertFalse(status.contains("erledigt"),status)
            XCTAssertTrue(b.ausgang.isEmpty)
            return b
        }
        let gewaehlt = ["Blumen gießen":"fertig","Blumen kaufen":"offen","Sandwich":"offen"]
        // Jede naheliegende Antwort trifft genau die gemeinte Aufgabe, genau einmal.
        for antwort in ["Blumen gießen","blumen gießen.","gießen","Blumen gießen ist erledigt","Blumen gießen abhaken",
                        "Nova, Blumen gießen ist erledigt"] {
            var b = try frisch()
            let s = try XCTUnwrap(b.bearbeiten(antwort,jetzt:abhakZeit),antwort)
            XCTAssertEqual(s,"Blumen gießen lokal erledigt.",antwort)
            XCTAssertEqual(abhakStand(b),gewaehlt,antwort)
            XCTAssertEqual(b.ausgang.count,1,antwort)
            XCTAssertTrue(b.klaerung.isEmpty)
            // Derselbe Titel noch einmal ist danach kein Auftrag mehr.
            XCTAssertNil(b.bearbeiten("Blumen kaufen",jetzt:abhakZeit))
            XCTAssertEqual(abhakStand(b),gewaehlt,antwort)
        }
        // Etwas ganz anderes: nichts geändert, Auswahl verbraucht. („Blumen“ allein lässt seit Runde 6 die Auswahl offen,
        // siehe testRueckfrageAntworten.)
        for antwort in ["Beide","Wie wird das Wetter","Sandwich"] {
            var b = try frisch()
            let s = try XCTUnwrap(b.bearbeiten(antwort,jetzt:abhakZeit),antwort)
            XCTAssertTrue(s.contains("Nichts geändert"),antwort + " · " + s)
            XCTAssertTrue(b.ausgang.isEmpty,antwort)
            XCTAssertTrue(b.klaerung.isEmpty,antwort)
            XCTAssertNil(b.bearbeiten("Blumen gießen",jetzt:abhakZeit),antwort)
            XCTAssertTrue(b.ausgang.isEmpty,antwort)
        }
        // Ein neuer vollständiger Auftrag statt einer Antwort gilt als neuer Auftrag.
        var b = try frisch()
        XCTAssertEqual(b.bearbeiten("Sandwich ist erledigt",jetzt:abhakZeit),"Sandwich lokal erledigt.")
        XCTAssertEqual(abhakStand(b),["Blumen gießen":"offen","Blumen kaufen":"offen","Sandwich":"fertig"])
        XCTAssertTrue(b.klaerung.isEmpty)
        // Die Rückfrage übersteht einen Neustart der App (Datei), die Antwort danach trifft dieselbe Auswahl.
        let ort = try Aufgabenbuch.datei("Rueckfrage" + UUID().uuidString.replacingOccurrences(of:"-",with:""))
        defer { try? FileManager.default.removeItem(at:ort) }
        try frisch().speichern(ort)
        var neu = try Aufgabenbuch.lesen(ort)
        XCTAssertEqual(neu.bearbeiten("Blumen gießen",jetzt:abhakZeit),"Blumen gießen lokal erledigt.")
        XCTAssertEqual(abhakStand(neu),gewaehlt)
        // Gemischt: Eindeutiges wird erledigt, zum Mehrdeutigen genau eine Frage, ohne „nichts geändert“.
        var m = abhakBuch("Blumen gießen","Blumen kaufen","Sandwich")
        let gemischt = try XCTUnwrap(m.bearbeiten("Sandwich und Blumen sind erledigt",jetzt:abhakZeit))
        XCTAssertTrue(gemischt.contains("Sandwich lokal erledigt."))
        XCTAssertEqual(gemischt.filter { $0 == "?" }.count,1)
        XCTAssertFalse(gemischt.contains("nichts geändert"),gemischt)
        XCTAssertEqual(m.ausgang.count,1)
        XCTAssertEqual(m.bearbeiten("Blumen kaufen",jetzt:abhakZeit),"Blumen kaufen lokal erledigt.")
        XCTAssertEqual(abhakStand(m),["Blumen gießen":"offen","Blumen kaufen":"fertig","Sandwich":"fertig"])
    }

    func testAbhakenStatusSagtWoDerHakenSteht() async throws {
        var b = abhakBuch("Blumen gießen")
        _ = b.bearbeiten("Blumen gießen ist erledigt",jetzt:abhakZeit)
        func status() -> String { b.bearbeiten("Abgehakt?",jetzt:abhakZeit) ?? "" }
        XCTAssertTrue(status().contains("Blumen gießen ist lokal erledigt."))
        XCTAssertTrue(status().contains("Abgleich"),status())
        XCTAssertFalse(status().contains("bestätigt"),status())
        b.ausgang[0].phase = "versucht"
        XCTAssertTrue(status().contains("lokal erledigt") && status().contains("unbestätigt"),status())
        b.ausgang[0].phase = "konflikt"
        XCTAssertTrue(status().contains("lokal erledigt") && status().contains("abweichend"),status())
        // Erst ohne offenen Posten ist es der Stand vom Nova-Server.
        b.ausgang = []
        XCTAssertFalse(status().contains("lokal"),status())
        XCTAssertTrue(status().contains("Blumen gießen ist erledigt") && status().contains("Abgleich"),status())
    }

    // Der ganze Weg mit der App-Schicht: Satz im Chat, Verbindung reißt beim Senden, Satz wird wiederholt,
    // App startet neu. Erwartet: genau ein „setzen“, danach nur Belegfragen, nie eine Chatnachricht und
    // an keiner Stelle eine Bestätigung, die der Nova-Server nicht gegeben hat.
    @MainActor
    func testAbhakenVerbindungsverlustUndNeustart() async throws {
        func arten(_ l: TestLeitung) throws -> [String] {
            try l.nachrichten.map { n in
                let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(n.koerper.utf8)) as? [String:Any])
                let art = obj["art"] as? String ?? "?"
                let modus = (obj["inhalt"] as? [String:Any])?["modus"] as? String
                return modus.map { art + ":" + $0 } ?? art
            }
        }
        func liste(_ status: String, _ fassung: String, folge: Int) -> String {
            basis.replacingOccurrences(of:#""aufgaben":[]"#,with:
                #""hausFest":true,"aufgabenVersion":1,"folgeAufgaben":\#(folge),"aufgaben":[{"platz":"probe","titel":"Blumen gießen","status":"\#(status)","ergebnis":"","quelle":"","anbieter":"","fassung":"\#(fassung)"}]"#)
        }
        func sagen(_ n: Nova, _ text: String) async throws -> String {
            n.chatEntwurf = text
            XCTAssertTrue(n.senden(text,gesprochen:false),text)
            XCTAssertNil(n.unterwegs,"Kein Chatversand: " + text)
            // Der angestoßene Abgleich läuft als eigene Aufgabe. Warten, bis er zur Ruhe kommt.
            for _ in 0..<50 { try await Task.sleep(nanoseconds: 4_000_000) }
            return n.lokaleAntwort
        }
        for angekommen in [true,false] {
            let l = TestLeitung()
            let id = "Abhakprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
            let datei = try Aufgabenbuch.datei(id)
            defer { try? FileManager.default.removeItem(at:datei) }
            let n = Nova(simuliertMit:l,testbindung:id)
            l.antworten = [anfang,liste("offen","eins",folge:1),verlauf,fragen]
            await n.anmelden()
            XCTAssertEqual(n.buch?.liste.first?.status,"offen")
            // Die Verbindung reißt genau beim Senden des Hakens. Ob er ankam, weiß das iPhone nicht.
            l.antworten = [nil]
            let erste = try await sagen(n,"Blumen gießen ist erledigt")
            XCTAssertFalse(erste.contains("bestätigt.") && !erste.contains("nicht bestätigt"),erste)
            let posten = try XCTUnwrap(n.buch?.ausgang.first)
            XCTAssertEqual(posten.phase,"versucht")
            XCTAssertEqual(n.buch?.liste.first?.status,"fertig")
            XCTAssertEqual(try arten(l).last,"basis_posten:setzen")
            // Der Nutzer wiederholt den Satz, zweimal, und fragt nach.
            let zahl = l.nachrichten.count
            for _ in 0..<2 {
                let s = try await sagen(n,"Blumen gießen ist erledigt")
                XCTAssertTrue(s.contains("erledigt") && s.contains("unbestätigt"),s)
            }
            let frage = try await sagen(n,"Abgehakt?")
            XCTAssertTrue(frage.contains("lokal erledigt") && frage.contains("unbestätigt"),frage)
            XCTAssertEqual(n.buch?.ausgang,[posten])
            XCTAssertEqual(l.nachrichten.count,zahl,"Wiederholung sendet nichts")
            XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang,[posten])

            // Neustart der App: neue Instanz, dieselbe Datei.
            let neu = Nova(simuliertMit:l,testbindung:id)
            let beleg = #"{"ok":true,"grund":"ok","daten":{"nummer":"\#(posten.nummer)","status":"\#(angekommen ? "gespeichert" : "unbekannt")"}}"#
            l.antworten = [anfang,liste(angekommen ? "fertig" : "offen",angekommen ? "zwei" : "eins",folge:angekommen ? 2 : 1),verlauf,fragen,
                           beleg,liste("fertig","zwei",folge:2)]
            await neu.anmelden()
            XCTAssertEqual(neu.buch?.liste.first?.status,"fertig","Der Haken bleibt sichtbar")
            XCTAssertEqual(neu.buch?.ausgang,[posten])
            let vorAbgleich = try await sagen(neu,"Abgehakt?")
            XCTAssertTrue(vorAbgleich.contains("unbestätigt"),vorAbgleich)
            await neu.abgleichen()
            if angekommen {
                XCTAssertEqual(neu.buch?.ausgang,[])
                XCTAssertTrue(neu.lokaleAntwort.contains("Vom Nova-Server bestätigt"),neu.lokaleAntwort)
                let danach = try await sagen(neu,"Abgehakt?")
                XCTAssertTrue(danach.contains("Blumen gießen ist erledigt") && !danach.contains("lokal"),danach)
                let nochmal = try await sagen(neu,"Blumen gießen ist erledigt")
                XCTAssertTrue(nochmal.contains("schon erledigt"),nochmal)
                XCTAssertEqual(neu.buch?.ausgang,[])
            } else {
                // Kein Beleg: nichts wird von selbst erneut gesendet, der Haken bleibt als unbestätigt stehen.
                XCTAssertEqual(neu.buch?.ausgang,[posten])
                XCTAssertTrue(neu.ohneBeleg.contains(posten.nummer))
                XCTAssertFalse(neu.lokaleAntwort.contains("Vom Nova-Server bestätigt"))
                let danach = try await sagen(neu,"Blumen gießen ist erledigt")
                XCTAssertTrue(danach.contains("unbestätigt"),danach)
                XCTAssertEqual(neu.buch?.ausgang,[posten])
            }
            let alle = try arten(l)
            XCTAssertEqual(alle.filter { $0 == "basis_posten:setzen" }.count,1,"Genau ein Schreibauftrag")
            XCTAssertEqual(alle.filter { $0 == "basis_posten:beleg" }.count,1)
            XCTAssertFalse(alle.contains("chat_senden"),"Der Satz wird nie zum Chatauftrag")
        }
    }

    // Runde 6 · verbliebene Alltagsprobleme aus Runde 5. Alle Titel und Sätze sind erfunden.

    // Ein allgemeines Wort ist kein Aufgabenname: „Alles erledigt“ darf „Alles aufräumen“ nicht treffen.
    func testAllgemeinesWortTrifftKeineAufgabe() async throws {
        for (titel, satz) in [("Alles aufräumen","Alles erledigt"),("Alles aufräumen","Alles ist erledigt"),
                              ("Alles aufräumen","Ich habe alles erledigt"),("Alles aufräumen","Alles abhaken"),
                              ("Alles aufräumen","Alles erledigt?"),("Alles aufräumen","Nova, alles ist erledigt"),
                              ("Das Auto waschen","Das ist erledigt"),("Das Auto waschen","Das habe ich erledigt"),
                              ("Das Auto waschen","Verschiebe das auf morgen"),("Das Auto waschen","Das auf morgen verschieben"),
                              ("Das Auto waschen","Benenne das in Fahrrad putzen um"),
                              ("Die Blumen gießen","Die ist erledigt"),("Heute Müll rausbringen","Heute erledigt"),
                              ("Schon mal Koffer packen","Schon erledigt"),("Rechnung für das Auto zahlen","Das ist erledigt"),
                              ("Noch Brot kaufen","Noch nicht erledigt"),("Alles aufräumen","Das alles ist erledigt"),
                              ("Alles aufräumen","Sandwich und alles sind erledigt?"),
                              // Ein Wort für fremde Listen oder Verneinung trifft keinen Titelteil (am Nova-Server ebenso).
                              ("Zahnarzt Termin machen","Termin ist erledigt"),("Kalender aufhängen","Kalender ist erledigt"),
                              ("Nie wieder zu spät","Nie abhaken")] {
            var b = abhakBuch(titel,"Sandwich")
            let vorher = b
            let s = b.bearbeiten(satz,jetzt:abhakZeit)
            XCTAssertEqual(b.liste,vorher.liste,satz + " · " + (s ?? "nil"))
            XCTAssertEqual(b.ausgang,[],satz)
            XCTAssertEqual(b.klaerung,[],satz)
            XCTAssertFalse((s ?? "").contains("lokal"),satz + " · " + (s ?? "nil"))
        }
        // Die lange Form sagt, warum nichts geschieht. Die kurze bleibt wie ohne passende Aufgabe beim Chat.
        var b = abhakBuch("Alles aufräumen","Sandwich")
        XCTAssertEqual(b.bearbeiten("Alles ist erledigt",jetzt:abhakZeit),"Mit „Alles“ allein ändere ich nichts. Nenne bitte den Aufgabentitel.")
        XCTAssertNil(b.bearbeiten("Alles erledigt",jetzt:abhakZeit))
        XCTAssertTrue(b.ausgang.isEmpty)
        // Der Titel oder ein eigenes Wort daraus trifft weiter, genau einmal.
        for satz in ["Alles aufräumen ist erledigt","Alles aufräumen erledigt","aufräumen ist erledigt","Das Aufräumen ist erledigt"] {
            var c = abhakBuch("Alles aufräumen","Sandwich")
            XCTAssertEqual(c.bearbeiten(satz,jetzt:abhakZeit),"Alles aufräumen lokal erledigt.",satz)
            XCTAssertEqual(c.ausgang.count,1,satz)
        }
        // Heißt eine Aufgabe genau so, ist der ganze Titel gemeint und nur dieser.
        var d = abhakBuch("Alles","Alles aufräumen")
        XCTAssertEqual(d.bearbeiten("Alles ist erledigt",jetzt:abhakZeit),"Alles lokal erledigt.")
        XCTAssertEqual(abhakStand(d),["Alles":"fertig","Alles aufräumen":"offen"])
        // Im gemischten Satz wird nur das Benannte erledigt.
        var e = abhakBuch("Alles aufräumen","Sandwich")
        let gemischt = try XCTUnwrap(e.bearbeiten("Sandwich und alles sind erledigt",jetzt:abhakZeit))
        XCTAssertTrue(gemischt.contains("Sandwich lokal erledigt.") && gemischt.contains("„alles“ allein"),gemischt)
        XCTAssertEqual(abhakStand(e),["Alles aufräumen":"offen","Sandwich":"fertig"])
    }

    // App und Nova-Server suchen gleich: ganzer Titel, sonst ganze Wörter an beliebiger Stelle. Mehrere Treffer: fragen.
    func testTitelsucheWieAmServer() async throws {
        for (titel, satz, ziel) in [("Blumen gießen","gießen ist erledigt","Blumen gießen"),("Blumen gießen","gießen erledigt","Blumen gießen"),
                                    ("Blumen gießen","gießen abhaken","Blumen gießen"),("Blumen gießen","Hake gießen ab","Blumen gießen"),
                                    ("Brot und Milch kaufen","Milch kaufen ist erledigt","Brot und Milch kaufen"),
                                    ("Brot und Milch kaufen","Brot und Milch ist erledigt","Brot und Milch kaufen"),
                                    ("Steuer 2026 abgeben","2026 ist erledigt","Steuer 2026 abgeben"),
                                    ("Steuer 2026 abgeben","Die Steuer habe ich erledigt","Steuer 2026 abgeben"),
                                    ("Blumen  gießen","blumen giessen  ist erledigt","Blumen  gießen")] {
            var b = abhakBuch(titel,"Sandwich")
            XCTAssertEqual(b.bearbeiten(satz,jetzt:abhakZeit),ziel + " lokal erledigt.",satz)
            XCTAssertEqual(b.ausgang.map(\.ziel.titel),[ziel],satz)
        }
        // Ein Wortteil ist kein Wort.
        var w = abhakBuch("Blumenwiese mähen","Sandwich")
        XCTAssertEqual(w.bearbeiten("Blumen ist erledigt",jetzt:abhakZeit),"Blumen nicht gefunden.")
        XCTAssertNil(w.bearbeiten("Blumen erledigt",jetzt:abhakZeit))
        XCTAssertTrue(w.ausgang.isEmpty)
        // Vorher traf nur der Titelanfang und hakte ohne Rückfrage ab. Jetzt wird wie am Nova-Server gefragt.
        for (eins, zwei, satz) in [("Blumen gießen","Rote Blumen kaufen","Blumen ist erledigt"),
                                   ("Blumen gießen","Rote Blumen kaufen","Blumen erledigt"),
                                   ("Müll rausbringen","Altpapier und Müll wegbringen","Müll abhaken"),
                                   ("Müll rausbringen","Altpapier und Müll wegbringen","Verschiebe Müll auf morgen")] {
            var b = abhakBuch(eins,zwei,"Sandwich")
            let frage = try XCTUnwrap(b.bearbeiten(satz,jetzt:abhakZeit),satz)
            XCTAssertEqual(frage.filter { $0 == "?" }.count,1,frage)
            XCTAssertTrue(frage.contains(eins) && frage.contains(zwei) && frage.contains("noch nichts geändert"),frage)
            XCTAssertTrue(b.ausgang.isEmpty,satz)
            XCTAssertEqual(Set(b.liste.map(\.status)),["offen"],satz)
            XCTAssertEqual(Set(b.liste.map(\.tag)),[""],satz)
        }
        // Aufzählung mit Komma wie am Nova-Server. Ein Titel mit „und“ bleibt ganz.
        var k = abhakBuch("Blumen gießen","Sandwich","Brot und Milch kaufen")
        XCTAssertEqual(k.bearbeiten("Blumen gießen, Sandwich sind erledigt",jetzt:abhakZeit),"Blumen gießen lokal erledigt. Sandwich lokal erledigt.")
        XCTAssertEqual(k.bearbeiten("Brot und Milch kaufen ist erledigt",jetzt:abhakZeit),"Brot und Milch kaufen lokal erledigt.")
        XCTAssertEqual(k.ausgang.count,3)
    }

    // Nach einer Rückfrage: ausdrückliche Antworten treffen, halbe Antworten lassen die Auswahl offen,
    // alles andere ändert nichts, wird nicht gesendet und beendet die Rückfrage mit einem klaren Satz.
    func testRueckfrageAntworten() async throws {
        func frisch(_ satz: String = "Blumen ist erledigt") throws -> Aufgabenbuch {
            var b = abhakBuch("Blumen gießen","Blumen kaufen","Sandwich")
            XCTAssertEqual(try XCTUnwrap(b.bearbeiten(satz,jetzt:abhakZeit)).filter { $0 == "?" }.count,1)
            XCTAssertEqual(b.klaerung.count,4)
            XCTAssertTrue(b.ausgang.isEmpty)
            return b
        }
        // Ausdrücklich beide Titel.
        for antwort in ["Blumen gießen und Blumen kaufen","blumen kaufen und blumen giessen."] {
            var b = try frisch()
            let s = try XCTUnwrap(b.bearbeiten(antwort,jetzt:abhakZeit))
            XCTAssertTrue(s.contains("Blumen gießen lokal erledigt.") && s.contains("Blumen kaufen lokal erledigt."),s)
            XCTAssertEqual(abhakStand(b),["Blumen gießen":"fertig","Blumen kaufen":"fertig","Sandwich":"offen"])
            XCTAssertEqual(b.ausgang.count,2)
            XCTAssertTrue(b.klaerung.isEmpty)
        }
        // Halbe Antwort: eine sichere zweite Rückfrage, die Auswahl bleibt, danach trifft der Titel genau einmal.
        var halb = try frisch()
        for _ in 0..<3 {
            let s = try XCTUnwrap(halb.bearbeiten("Blumen",jetzt:abhakZeit))
            XCTAssertEqual(s,"Das passt noch zu mehreren Aufgaben: Blumen gießen, Blumen kaufen. Nichts geändert. Antworte mit dem ganzen Titel.")
            XCTAssertTrue(halb.ausgang.isEmpty)
            XCTAssertEqual(halb.klaerung.count,4)
        }
        XCTAssertEqual(halb.bearbeiten("Blumen kaufen",jetzt:abhakZeit),"Blumen kaufen lokal erledigt.")
        XCTAssertEqual(halb.ausgang.count,1)
        XCTAssertNil(halb.bearbeiten("Blumen gießen",jetzt:abhakZeit),"Die Auswahl ist verbraucht")
        XCTAssertEqual(halb.ausgang.count,1)
        // Unpassend: Zustimmung ohne Titel, fremde Aufgabe, Zählwort, Frage, Titel mit Fragezeichen, anderes Thema,
        // ein Titel aus der Auswahl zusammen mit einem fremden. Nie eine Änderung, nie eine offene Auswahl danach.
        for anfang in ["Blumen ist erledigt","Verschiebe Blumen auf morgen um 9","Benenne Blumen in Strauß besorgen um"] {
            for antwort in ["Ja","Beide","Alle","Keine","Die erste","Sandwich","Blumen gießen?","Wie wird das Wetter morgen in Köln?",
                            "Blumen gießen und Sandwich","Blumen gießen und Blumen gießen","Erinnere mich an den Zahnarzt","Das","ok"] {
                var b = try frisch(anfang)
                let vorher = b
                XCTAssertEqual(b.bearbeiten(antwort,jetzt:abhakZeit),Aufgabenbuch.verworfen,anfang + " · " + antwort)
                XCTAssertEqual(b.liste,vorher.liste,antwort)
                XCTAssertTrue(b.ausgang.isEmpty,antwort)
                XCTAssertTrue(b.klaerung.isEmpty,antwort)
                // Derselbe Text noch einmal ist danach eine gewöhnliche Eingabe, kein Auftrag an die Auswahl.
                let danach = b
                XCTAssertNil(b.bearbeiten(antwort,jetzt:abhakZeit),antwort)
                XCTAssertEqual(b,danach,antwort)
            }
        }
        XCTAssertTrue(Aufgabenbuch.verworfen.contains("Nichts geändert") && Aufgabenbuch.verworfen.contains("nichts gesendet"))
        XCTAssertFalse(Aufgabenbuch.verworfen.contains("erledigt"))
        // Beide Titel gelten nur beim Abhaken, nicht beim Verschieben oder Umbenennen.
        var v = try frisch("Verschiebe Blumen auf morgen")
        XCTAssertEqual(v.bearbeiten("Blumen gießen und Blumen kaufen",jetzt:abhakZeit),Aufgabenbuch.verworfen)
        XCTAssertEqual(Set(v.liste.map(\.tag)),[""])
        // Die Auswahl gilt für den Auftrag, zu dem gefragt wurde: Datum und Uhrzeit bleiben erhalten.
        var t = try frisch("Verschiebe Blumen auf morgen um 9")
        XCTAssertEqual(t.bearbeiten("kaufen",jetzt:abhakZeit),"Blumen kaufen lokal verschoben auf 21.12.2026 um 09:00 Uhr.")
        XCTAssertEqual(t.ausgang.count,1)
        // Hat sich die Liste seit der Rückfrage geändert, gilt die Auswahl nicht mehr. Auch dann: nichts geändert, klarer Satz.
        var alt = try frisch()
        alt.klaerung = [""]
        XCTAssertEqual(alt.bearbeiten("Blumen gießen",jetzt:abhakZeit),Aufgabenbuch.verworfen)
        XCTAssertTrue(alt.ausgang.isEmpty && alt.klaerung.isEmpty)
    }

    // Rückgängig gibt es nicht. Die Bitte wird ehrlich beantwortet, ändert nichts und läuft nicht als Chatnachricht weiter.
    func testRueckgaengigWirdEhrlichAbgelehnt() async throws {
        let bitten = ["Rückgängig","Rückgängig!","Mach das rückgängig","Bitte rückgängig machen","Kannst du das rückgängig machen?",
                      "Nova, mach das bitte wieder rückgängig","Das war falsch","Das war ein Versehen","Nimm das zurück","Undo",
                      "Blumen gießen ist doch nicht erledigt","Blumen gießen ist nicht erledigt","Blumen gießen wieder öffnen",
                      "Die Blumen sind noch nicht fertig"]
        for phase in ["lokal","versucht","konflikt",""] {
            for bitte in bitten {
                var b = abhakBuch("Blumen gießen","Sandwich")
                XCTAssertEqual(b.bearbeiten("Blumen gießen ist erledigt",jetzt:abhakZeit),"Blumen gießen lokal erledigt.")
                if phase.isEmpty { b.ausgang = [] } else { b.ausgang[0].phase = phase }
                let vorher = b
                let s = try XCTUnwrap(b.bearbeiten(bitte,jetzt:abhakZeit),phase + " · " + bitte)
                XCTAssertTrue(s.hasPrefix("Rückgängig machen kann Nova bei eigenen Aufgaben noch nicht. Ich habe nichts geändert. Blumen gießen ist "),s)
                XCTAssertEqual(s.contains("lokal erledigt"),!phase.isEmpty,phase + " · " + s)
                XCTAssertEqual(b,vorher,phase + " · " + bitte)
            }
        }
        // Ohne vorherige eigene Änderung ist „Rückgängig“ keine Aufgabensache: Chat wie bisher.
        var leer = abhakBuch("Blumen gießen","Sandwich")
        let vorher = leer
        for bitte in ["Rückgängig","Mach das rückgängig","Das war falsch","Blumen gießen ist nicht erledigt","Sandwich wieder öffnen",
                      "Das Wetter ist nicht fertig","Ist Blumen gießen nicht erledigt?"] {
            XCTAssertNil(leer.bearbeiten(bitte,jetzt:abhakZeit),bitte)
            XCTAssertEqual(leer,vorher,bitte)
        }
        // Eine offene Rückfrage bleibt von der Bitte unberührt.
        var m = abhakBuch("Blumen gießen","Blumen kaufen","Sandwich")
        _ = m.bearbeiten("Sandwich und Blumen sind erledigt",jetzt:abhakZeit)
        XCTAssertEqual(m.klaerung.count,4)
        XCTAssertTrue((m.bearbeiten("Rückgängig",jetzt:abhakZeit) ?? "").contains("Sandwich ist lokal erledigt"))
        XCTAssertEqual(m.klaerung.count,4)
        XCTAssertEqual(m.ausgang.count,1)
        XCTAssertEqual(m.bearbeiten("Blumen kaufen",jetzt:abhakZeit),"Blumen kaufen lokal erledigt.")
    }

    // Über die App-Schicht: Rückfrage, Unterbrechung durch Neustart, unpassender Text, zweites Senden.
    // Der Text geht nicht verloren, wird nicht heimlich gesendet und löst nie eine Aufgabenänderung aus.
    @MainActor
    func testRueckfrageUnterbrechungUeberNova() async throws {
        func arten(_ l: TestLeitung) throws -> [String] {
            try l.nachrichten.map { n in
                let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(n.koerper.utf8)) as? [String:Any])
                let art = obj["art"] as? String ?? "?"
                let modus = (obj["inhalt"] as? [String:Any])?["modus"] as? String
                return modus.map { art + ":" + $0 } ?? art
            }
        }
        func zeile(_ platz: String, _ titel: String) -> String {
            #"{"platz":"\#(platz)","titel":"\#(titel)","status":"offen","ergebnis":"","quelle":"","anbieter":"","fassung":"eins"}"#
        }
        let liste = basis.replacingOccurrences(of:#""aufgaben":[]"#,with:
            #""hausFest":true,"aufgabenVersion":1,"folgeAufgaben":1,"aufgaben":["# +
            zeile("eins","Blumen gießen") + "," + zeile("zwei","Blumen kaufen") + "]")
        func ruhe() async throws { for _ in 0..<50 { try await Task.sleep(nanoseconds: 4_000_000) } }
        let l = TestLeitung()
        let id = "Rueckfrageprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at:datei) }
        let n = Nova(simuliertMit:l,testbindung:id)
        l.antworten = [anfang,liste,verlauf,fragen]
        await n.anmelden()
        XCTAssertEqual(n.buch?.liste.count,2)
        let start = l.nachrichten.count

        // Mehrdeutig: eine lokale Rückfrage, nichts gesendet.
        n.chatEntwurf = "Blumen ist erledigt"
        XCTAssertTrue(n.senden("Blumen ist erledigt",gesprochen:false))
        try await ruhe()
        XCTAssertTrue(n.lokaleAntwort.contains("Welche Aufgabe meinst du") && n.lokaleAntwort.contains("noch nichts geändert"),n.lokaleAntwort)
        XCTAssertEqual(n.chatEntwurf,"")
        XCTAssertEqual(l.nachrichten.count,start)

        // Unterbrechung: Die App startet neu. Die Rückfrage steht in der Datei, sonst nichts.
        let neu = Nova(simuliertMit:l,testbindung:id)
        l.antworten = [anfang,liste,verlauf,fragen]
        await neu.anmelden()
        XCTAssertEqual(neu.buch?.klaerung.count,4)
        XCTAssertEqual(neu.buch?.ausgang,[])
        let nachStart = l.nachrichten.count

        // Statt einer Antwort ein ganz anderer Text: nicht ausgeführt, nicht gesendet, nicht verloren.
        let fremd = "Wie wird das Wetter morgen in Köln?"
        neu.chatEntwurf = fremd
        XCTAssertFalse(neu.senden(fremd,gesprochen:false),"Kein Senden begonnen")
        try await ruhe()
        XCTAssertNil(neu.unterwegs)
        XCTAssertEqual(neu.chatEntwurf,fremd,"Der Text bleibt im Eingabefeld")
        XCTAssertTrue(neu.lokaleAntwort.hasPrefix(Aufgabenbuch.verworfen),neu.lokaleAntwort)
        XCTAssertTrue(neu.lokaleAntwort.contains("Dein Text steht noch im Eingabefeld") && neu.lokaleAntwort.contains("Sende ihn noch einmal"),neu.lokaleAntwort)
        XCTAssertEqual(l.nachrichten.count,nachStart,"Nichts ging zum Nova-Server")
        XCTAssertEqual(neu.buch?.klaerung,[])
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).klaerung,[],"Das Ende der Rückfrage ist gespeichert")
        XCTAssertEqual(neu.buch?.ausgang,[])
        XCTAssertEqual(Set(neu.buch?.liste.map(\.status) ?? []),["offen"])

        // Erst das zweite, bewusste Senden geht den normalen Chatweg, genau einmal, ohne Aufgabenänderung.
        l.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":1,"wer":"nutzer","text":"Wie wird das Wetter morgen in Köln?","zeit":1},"antwort":{"nr":2,"wer":"nova","text":"Probe","zeit":2},"ausgefuehrt":false}}"#]
        XCTAssertTrue(neu.senden(fremd,gesprochen:false))
        XCTAssertEqual(neu.unterwegs,fremd)
        try await ruhe()
        XCTAssertEqual(neu.chatEntwurf,"")
        XCTAssertEqual(try arten(l).filter { $0 == "chat_senden" }.count,1)
        XCTAssertEqual(neu.buch?.ausgang,[])

        // Ein neuer vollständiger Satz gilt, genau einmal. Die Verbindung reißt beim Senden des Hakens.
        l.antworten = [nil]
        neu.chatEntwurf = "Blumen gießen ist erledigt"
        XCTAssertTrue(neu.senden("Blumen gießen ist erledigt",gesprochen:false))
        try await ruhe()
        let posten = try XCTUnwrap(neu.buch?.ausgang.first)
        XCTAssertEqual(neu.buch?.ausgang.count,1)
        XCTAssertEqual(posten.ziel.titel,"Blumen gießen")
        XCTAssertEqual(posten.phase,"versucht")
        // Rückgängig direkt danach: ehrliche Antwort, kein zweiter Posten, keine Chatnachricht.
        neu.chatEntwurf = "Rückgängig"
        XCTAssertTrue(neu.senden("Rückgängig",gesprochen:false))
        try await ruhe()
        XCTAssertNil(neu.unterwegs)
        XCTAssertTrue(neu.lokaleAntwort.contains("Rückgängig machen kann Nova") && neu.lokaleAntwort.contains("unbestätigt"),neu.lokaleAntwort)
        XCTAssertEqual(neu.buch?.ausgang,[posten])
        let alle = try arten(l)
        XCTAssertEqual(alle.filter { $0 == "chat_senden" }.count,1,"Nur die bewusst gesendete Frage")
        XCTAssertEqual(alle.filter { $0 == "basis_posten:setzen" }.count,1,"Genau ein Schreibauftrag")

        // Offline, nur die lokale Liste: derselbe Schutz. Der Satz verspricht dort kein späteres Senden.
        let l2 = TestLeitung()
        let id2 = "Rueckfrageoffline" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei2 = try Aufgabenbuch.datei(id2)
        defer { try? FileManager.default.removeItem(at:datei2) }
        var buch = abhakBuch("Blumen gießen","Blumen kaufen")
        buch.revision = 1
        XCTAssertNotNil(buch.bearbeiten("Blumen ist erledigt",jetzt:abhakZeit))
        try buch.speichern(datei2)
        let off = Nova(simuliertMit:l2,testbindung:id2)
        l2.antworten = [nil]
        await off.anmelden()
        off.testPruefen = { $0 == "Gesicht" }
        await off.lokalOeffnen()
        XCTAssertTrue(off.nurAufgaben)
        let gesendet = l2.nachrichten.count
        off.chatEntwurf = "Beide"
        XCTAssertFalse(off.senden("Beide",gesprochen:false))
        XCTAssertEqual(off.lokaleAntwort,Aufgabenbuch.verworfen + " Dein Text steht noch im Eingabefeld.")
        XCTAssertEqual(off.chatEntwurf,"Beide")
        XCTAssertEqual(off.buch?.ausgang,[])
        XCTAssertEqual(try Aufgabenbuch.lesen(datei2).klaerung,[])
        XCTAssertFalse(off.senden("Beide",gesprochen:false))
        XCTAssertEqual(off.lokaleAntwort,"Offline kann ich nur eigene Aufgaben bearbeiten.")
        XCTAssertEqual(l2.nachrichten.count,gesendet,"Offline geht nichts hinaus")
        XCTAssertEqual(off.buch?.ausgang,[])
    }

    // Runde 6 und 7 · Tagesblatt an echten Zuständen der App-Schicht. Die Eingänge kommen aus einer laufenden `Nova`
    // und einer echten `Tagesmappe` (Plandatei auf der Platte), abgeleitet über dieselbe Funktion wie in der Ansicht
    // (`Startblatt.aus`, `Tageszugang`). Die Ansicht selbst läuft unter Linux nicht: Geprüft wird, was das Blatt in
    // diesen Zuständen sagt und wohin es führt, nicht wie es aussieht. Alle Daten sind erfunden.
    //
    // Runde 7 ersetzt die drei in Runde 6 nur festgehaltenen Befunde durch das korrigierte Verhalten:
    //   1 · Ohne Beleg, bei Konflikt und bei unlesbarer Ablage steht nie eine Erfolgsaussage da, und das Blatt nennt
    //       den bestehenden Weg unter „Aufgaben“. Das Blatt sendet und ändert dabei nichts.
    //   2 · Vor 8 und ab 22 Uhr ist das Blatt da. Kalender, Erinnerungen und Vorlesen bleiben bei 8 bis 22 Uhr.
    //   3 · Kaltstart ohne Nova-Server: Nach der lokalen Öffnung mit Face ID ist „Mein Tag“ zugänglich.
    private func blattListe(_ status: String, _ fassung: String, folge: Int) -> String {
        basis.replacingOccurrences(of:#""aufgaben":[]"#,with:
            #""hausFest":true,"aufgabenVersion":1,"folgeAufgaben":\#(folge),"aufgaben":[{"platz":"probe","titel":"Blumen gießen","status":"\#(status)","ergebnis":"","quelle":"","anbieter":"","fassung":"\#(fassung)"}]"#)
    }
    private func blattRuhe() async throws { for _ in 0..<50 { try await Task.sleep(nanoseconds: 4_000_000) } }
    private func blattUhr(_ stunde: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: stunde, minute: minute, second: 0, of: Date())!
    }
    private func blattSetzen(_ l: TestLeitung) -> Int { l.nachrichten.filter { $0.koerper.contains("setzen") }.count }

    /// Angemeldet, Haken im Chat, die Verbindung reißt beim Senden, Neustart, der Nova-Server kennt keinen Beleg.
    @MainActor
    private func blattOhneBeleg(_ l: TestLeitung, _ id: String, _ mappe: Tagesmappe) async throws -> (Nova, Aenderung) {
        let mittag = blattUhr(12, 0)
        let n = Nova(simuliertMit:l,testbindung:id)
        l.antworten = [anfang,blattListe("offen","eins",folge:1),verlauf,fragen]
        await n.anmelden()
        // 1 · Angemeldet, alles abgeglichen: die einzige Lage mit „Verbunden“ ohne Zusatz.
        var b = Startblatt.aus(n,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(b.status,"Verbunden mit Nova zu Hause")
        XCTAssertEqual(b.abgleichWeg,"")
        XCTAssertFalse(b.brauchtKlaerung)
        XCTAssertEqual(b.zeilen.map(\.titel),["Planprobe gestern","Planprobe spät"])
        // 2 · Haken im Chat, die Verbindung reißt beim Senden. Kein „Verbunden“, der Plan bleibt stehen,
        //     und der Weg zu „Aufgaben“ steht da.
        l.antworten = [nil]
        n.chatEntwurf = "Blumen gießen ist erledigt"
        XCTAssertTrue(n.senden("Blumen gießen ist erledigt",gesprochen:false))
        try await blattRuhe()
        XCTAssertEqual(n.buch?.ausgang.first?.phase,"versucht")
        b = Startblatt.aus(n,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertFalse(b.status.hasPrefix("Verbunden"),b.status)
        XCTAssertTrue(b.statusIstStoerung)
        XCTAssertEqual(b.abgleichWeg,"Empfang unter Aufgaben prüfen")
        XCTAssertEqual(b.zeilen.map(\.titel),["Planprobe gestern","Planprobe spät"])
        XCTAssertNotEqual(b.eines,.entscheidung,"Unbekannter Kartenstand wird nicht als Entscheidung gezeigt")
        // 3 · Neustart mit Verbindung, der Beleg fehlt.
        let neu = Nova(simuliertMit:l,testbindung:id)
        let posten = try XCTUnwrap(try Aufgabenbuch.lesen(try Aufgabenbuch.datei(id)).ausgang.first)
        let unbekannt = #"{"ok":true,"grund":"ok","daten":{"nummer":"\#(posten.nummer)","status":"unbekannt"}}"#
        l.antworten = [anfang,blattListe("offen","eins",folge:1),verlauf,fragen,unbekannt]
        await neu.anmelden()
        // Zwischen Anmeldung und Belegprüfung: gesendet, Empfang unbestätigt. Auch das ist kein Erfolg.
        b = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(b.status,"Verbunden · Empfang einer Änderung noch unbestätigt")
        XCTAssertFalse(b.brauchtKlaerung)
        await neu.abgleichen()
        XCTAssertTrue(neu.ohneBeleg.contains(posten.nummer))
        return (neu,posten)
    }

    @MainActor
    private func blattMappe(_ id: String) throws -> Tagesmappe {
        let mittag = blattUhr(12, 0)
        Merker.probe = Kopplung(adresse: "", fingerabdruck: "", geraet: id, bestaetigt: true, laufnummer: 0)
        let mappe = Tagesmappe()
        mappe.laden()
        XCTAssertTrue(mappe.bereit)
        XCTAssertTrue(mappe.speichern(Tagesaufgabe(titel: "Planprobe gestern", faellig: mittag.addingTimeInterval(-86_400))))
        XCTAssertTrue(mappe.speichern(Tagesaufgabe(titel: "Planprobe spät", faellig: blattUhr(23, 45))))
        return mappe
    }
    private func blattAufraeumen(_ id: String) {
        if let ort = try? Aufgabenbuch.datei(id) { try? FileManager.default.removeItem(at:ort) }
        Merker.probe = nil
    }

    @MainActor
    func testTagesblattAnEchtenZustaenden() async throws {
        let mittag = blattUhr(12, 0)
        let l = TestLeitung()
        let id = "Blattprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        defer { blattAufraeumen(id) }
        let mappe = try blattMappe(id)
        let (neu,posten) = try await blattOhneBeleg(l,id,mappe)
        let datei = try Aufgabenbuch.datei(id)

        // Befund 1a · Ohne Beleg: keine Erfolgsaussage, der Satz sagt, dass es sich nicht von selbst klärt,
        // und der Weg führt zu „Aufgaben“ (dort steht „Diese Änderung erneut senden“).
        var z = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(z.status,"Verbunden · Ein Empfangsbeleg fehlt. Das klärt sich nicht von selbst.")
        XCTAssertTrue(z.brauchtKlaerung)
        XCTAssertFalse(z.statusIstStoerung)
        XCTAssertEqual(z.abgleichWeg,"Fehlenden Beleg unter Aufgaben klären")
        XCTAssertNil(z.aktion,"Das Blatt hat keine eigene Aktion für den Abgleich")
        XCTAssertEqual(z.zeilen.map(\.titel),["Planprobe gestern","Planprobe spät"],"Der Plan bleibt daneben stehen")
        // Es bleibt so, auch nach weiteren Abgleichen. Das Blatt zu bilden sendet nichts und ändert die Datei nicht.
        let setzenVorher = blattSetzen(l)
        for _ in 0..<3 {
            l.antworten = [#"{"ok":true,"grund":"ok","daten":{"nummer":"\#(posten.nummer)","status":"unbekannt"}}"#]
            await neu.abgleichen()
            let gesendet = l.nachrichten.count
            let bytes = try Data(contentsOf:datei)
            for _ in 0..<5 { z = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag) }
            XCTAssertEqual(l.nachrichten.count,gesendet,"Das Blatt sendet nie")
            XCTAssertEqual(try Data(contentsOf:datei),bytes,"Das Blatt ändert die Ablage nie")
            XCTAssertEqual(z.status,"Verbunden · Ein Empfangsbeleg fehlt. Das klärt sich nicht von selbst.")
            XCTAssertEqual(neu.buch?.ausgang.first?.phase,"versucht")
        }
        XCTAssertEqual(blattSetzen(l),setzenVorher,"Ohne den Tipp unter „Aufgaben“ wird nichts erneut gesendet")

        // Befund 1b · Der bestehende Weg „Diese Änderung erneut senden“: Der Dienst meldet eine Abweichung.
        let konflikt = #"{"ok":true,"grund":"ok","daten":{"nummer":"\#(posten.nummer)","status":"konflikt"}}"#
        l.antworten = [konflikt,blattListe("wartet","drei",folge:2)]
        await neu.abgleichen(wiederholen: try XCTUnwrap(neu.buch?.ausgang.first))
        XCTAssertEqual(blattSetzen(l),setzenVorher+1,"Genau ein erneutes Senden, mit derselben Nummer")
        XCTAssertEqual(neu.buch?.ausgang.first?.phase,"konflikt")
        z = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(z.status,"Verbunden · Abweichender Aufgabenstand. Das klärt sich nicht von selbst.")
        XCTAssertTrue(z.brauchtKlaerung)
        XCTAssertEqual(z.abgleichWeg,"Abweichung unter Aufgaben klären")
        let gesendet = l.nachrichten.count
        await neu.abgleichen()
        XCTAssertEqual(l.nachrichten.count,gesendet,"Ein Konflikt wird nie von selbst gesendet")
        XCTAssertEqual(Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag).status,z.status)
        // Reißt jetzt die Verbindung ab, spricht die Zeile vom Netz. Der Weg zum Konflikt bleibt stehen.
        l.antworten = [nil]
        await neu.auffrischen()
        if neu.stand == .nichtErreichbar {
            let weg = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
            XCTAssertFalse(weg.status.hasPrefix("Verbunden"))
            XCTAssertEqual(weg.abgleichWeg,"Abweichung unter Aufgaben klären")
            XCTAssertTrue(weg.brauchtKlaerung)
        } else {
            XCTFail("Die Probe hat keinen Verbindungsabriss erzeugt")
        }
        l.antworten = [verlauf,fragen]
        await neu.auffrischen()
        XCTAssertEqual(neu.stand,.verbunden)
        // Erst die Entscheidung unter „Aufgaben“ („Serverfassung behalten“) löst den Stand auf.
        neu.konflikt(try XCTUnwrap(neu.buch?.ausgang.first),fassung:"drei",lokal:false)
        XCTAssertEqual(neu.buch?.offen,false)
        z = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(z.status,"Verbunden mit Nova zu Hause")
        XCTAssertEqual(z.abgleichWeg,"")
        XCTAssertFalse(z.brauchtKlaerung)

        // Befund 2 · Zeitfenster: Die Karte „Heute“ hängt nicht an der Uhrzeit, das Blatt zeigt früh und spät
        // dieselben Aufgaben. Kalender, Erinnerungen und Vorlesen bleiben bei 8 bis 22 Uhr.
        for (stunde, minute, hell) in [(0,5,false),(7,30,false),(7,59,false),(8,0,true),(21,59,true),(22,0,false),(22,30,false)] {
            let zeit = blattUhr(stunde, minute)
            XCTAssertTrue(Tageszugang.karte(vorn:true,angemeldet:neu.basis != nil),"\(stunde):\(minute)")
            XCTAssertEqual(Tageszugang.ueberblick(zeit),hell,"\(stunde):\(minute)")
            XCTAssertEqual(Tageszugang.ueberblick(zeit),Morgenblick.offen(zeit))
            let frueh = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:zeit)
            XCTAssertEqual(frueh.zeilen.map(\.titel),["Planprobe gestern","Planprobe spät"],"\(stunde):\(minute)")
            XCTAssertEqual(frueh.zeilen.first?.ueberfaellig,true)
            XCTAssertEqual(frueh.status,"Verbunden mit Nova zu Hause")
        }
        XCTAssertFalse(Tageszugang.karte(vorn:false,angemeldet:true))
        // Abgemeldet: keine Karte, kein offener Plan.
        neu.sperren()
        XCTAssertFalse(Tageszugang.karte(vorn:true,angemeldet:neu.basis != nil))
        XCTAssertFalse(Tageszugang.planOffen(angemeldet:neu.basis != nil,lokalGeoeffnet:neu.nurAufgaben))
    }

    /// Befund 1 · der gute Ausgang und die unlesbare Ablage.
    @MainActor
    func testTagesblattBelegUndAblage() async throws {
        let mittag = blattUhr(12, 0)
        let l = TestLeitung()
        let id = "Blattbeleg" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        defer { blattAufraeumen(id) }
        let mappe = try blattMappe(id)
        let (neu,posten) = try await blattOhneBeleg(l,id,mappe)
        // „Diese Änderung erneut senden“, der Nova-Server speichert und bestätigt. Erst danach steht „Verbunden“ allein.
        XCTAssertNotEqual(Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag).status,"Verbunden mit Nova zu Hause")
        l.antworten = [#"{"ok":true,"grund":"ok","daten":{"nummer":"\#(posten.nummer)","status":"gespeichert"}}"#,
                       blattListe("fertig","zwei",folge:2)]
        await neu.abgleichen(wiederholen: try XCTUnwrap(neu.buch?.ausgang.first))
        XCTAssertEqual(neu.buch?.offen,false)
        XCTAssertTrue(neu.ohneBeleg.isEmpty)
        let z = Startblatt.aus(neu,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(z.status,"Verbunden mit Nova zu Hause")
        XCTAssertEqual(z.abgleichWeg,"")

        // Die Ablage der eigenen Aufgaben auf dem iPhone ist unlesbar: Stand unbekannt, nie „Verbunden“ allein.
        let id2 = "Blattdefekt" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei2 = try Aufgabenbuch.datei(id2)
        defer { try? FileManager.default.removeItem(at:datei2) }
        try Data("kaputt".utf8).write(to:datei2)
        let l2 = TestLeitung()
        let defekt = Nova(simuliertMit:l2,testbindung:id2)
        l2.antworten = [anfang,blattListe("offen","eins",folge:1),verlauf,fragen]
        await defekt.anmelden()
        XCTAssertNil(defekt.buch)
        let d = Startblatt.aus(defekt,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag)
        XCTAssertEqual(d.status,"Verbunden · Aufgabenstand auf diesem iPhone ungeklärt")
        XCTAssertTrue(d.brauchtKlaerung)
        XCTAssertEqual(d.abgleichWeg,"Aufgabenstand unter Aufgaben prüfen")
        XCTAssertEqual(try Data(contentsOf:datei2),Data("kaputt".utf8),"Die unlesbare Datei wird nicht überschrieben")
        // Führt der Nova-Server die Aufgaben in der alten Fassung, gibt es keine Ablage und nichts zu klären.
        let l3 = TestLeitung()
        let altdienst = Nova(simuliertMit:l3,testbindung:"Blattalt" + UUID().uuidString.replacingOccurrences(of:"-",with:""))
        l3.antworten = [anfang,basis,verlauf,fragen]
        await altdienst.anmelden()
        XCTAssertNil(altdienst.buch)
        XCTAssertEqual(Startblatt.aus(altdienst,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag).status,"Verbunden mit Nova zu Hause")
    }

    /// Befund 3 · Kaltstart ohne Nova-Server. Die Mappe wird so geöffnet und geschlossen wie in WurzelAnsicht:
    /// allein nach `Tageszugang.planOffen`.
    @MainActor
    func testTagesblattKaltstartLokal() async throws {
        let mittag = blattUhr(12, 0)
        let id = "Blattkalt" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        defer { blattAufraeumen(id) }
        // Vorgeschichte: einmal angemeldet, ein Haken liegt noch auf dem iPhone. Dann wird die App beendet.
        let vorher = try blattMappe(id)
        let l0 = TestLeitung()
        _ = try await blattOhneBeleg(l0,id,vorher)
        vorher.schliessen()
        let datei = try Aufgabenbuch.datei(id)
        let ordner = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
            .appendingPathComponent("Tagesplan")
        func planBytes() throws -> [String: Data] {
            var daten = [String: Data]()
            let baum = try XCTUnwrap(FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: nil))
            for case let url as URL in baum where !url.hasDirectoryPath { daten[url.path] = try Data(contentsOf: url) }
            return daten
        }

        let l = TestLeitung()
        let kalt = Nova(simuliertMit:l,testbindung:id)
        let mappe = Tagesmappe()
        func zugang() {                                  // WurzelAnsicht: onChange(Tageszugang.planOffen)
            let offen = Tageszugang.planOffen(angemeldet:kalt.basis != nil,lokalGeoeffnet:kalt.nurAufgaben)
            if !offen { mappe.schliessen() } else if !mappe.bereit { mappe.laden() }
        }
        l.antworten = [nil]
        await kalt.anmelden()
        zugang()
        XCTAssertEqual(kalt.stand,.nichtErreichbar)
        XCTAssertNil(kalt.basis)
        // Vor Face ID bleibt alles zu: kein Plan, keine Karte.
        XCTAssertFalse(mappe.bereit)
        XCTAssertTrue(mappe.plan.punkte.isEmpty)
        XCTAssertFalse(Tageszugang.karte(vorn:true,angemeldet:kalt.basis != nil))
        // Face ID abgelehnt: weiter zu.
        kalt.testPruefen = { _ in false }
        await kalt.lokalOeffnen()
        zugang()
        XCTAssertFalse(kalt.nurAufgaben)
        XCTAssertFalse(mappe.bereit)
        // Face ID bestätigt: Der Plan auf dem iPhone ist da, ohne eine weitere Nachricht an den Nova-Server.
        let gesendet = l.nachrichten.count
        let bytes = try planBytes()
        let buchBytes = try Data(contentsOf:datei)
        kalt.testPruefen = { $0 == "Gesicht" }
        await kalt.lokalOeffnen()
        zugang()
        XCTAssertTrue(kalt.nurAufgaben)
        XCTAssertNil(kalt.basis)
        XCTAssertTrue(mappe.bereit)
        for stunde in [6,12,23] {
            let b = Startblatt.aus(kalt,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:blattUhr(stunde,10))
            XCTAssertEqual(b.status,"Ohne Nova zu Hause geöffnet · Mein Tag liegt auf diesem iPhone")
            XCTAssertFalse(b.status.contains("Verbunden"))
            XCTAssertTrue(b.statusIstStoerung)
            XCTAssertEqual(b.zeilen.map(\.titel),["Planprobe gestern","Planprobe spät"],"\(stunde) Uhr")
            XCTAssertEqual(b.zeilen.first?.vorlesen.contains("überfällig"),true)
            XCTAssertEqual(b.abgleichWeg,"","In der lokalen Öffnung steht die Aufgabenliste direkt darunter")
            XCTAssertNil(b.aktion)
            XCTAssertNotEqual(b.eines,.entscheidung,"Ohne Nova-Server ist über Entscheidungen nichts bekannt")
        }
        XCTAssertEqual(l.nachrichten.count,gesendet,"Öffnen und Anzeigen senden nichts")
        XCTAssertEqual(try planBytes(),bytes,"Öffnen und Anzeigen ändern den Plan nicht")
        XCTAssertEqual(try Data(contentsOf:datei),buchBytes,"Öffnen und Anzeigen ändern die Aufgabenablage nicht")
        XCTAssertEqual(kalt.buch?.ausgang.count,1,"Der ausstehende Haken bleibt, wie er war")
        XCTAssertEqual(kalt.buch?.ausgang.first?.phase,"versucht")
        // Im Plan arbeiten geht lokal (derselbe Weg wie „Erledigt“ in „Mein Tag“) und bleibt umkehrbar.
        var erledigt = try XCTUnwrap(mappe.plan.punkte.first { $0.titel == "Planprobe gestern" })
        erledigt.abschliessen(am: mittag)
        XCTAssertTrue(mappe.speichern(erledigt))
        XCTAssertEqual(Startblatt.aus(kalt,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag).zeilen.map(\.titel),["Planprobe spät"])
        mappe.rueckgaengig()
        XCTAssertEqual(Startblatt.aus(kalt,planLesbar:mappe.bereit,plan:mappe.plan,jetzt:mittag).zeilen.map(\.titel),
                       ["Planprobe gestern","Planprobe spät"])
        XCTAssertEqual(l.nachrichten.count,gesendet,"„Mein Tag“ bleibt auf dem iPhone")
        XCTAssertEqual(try Data(contentsOf:datei),buchBytes)
        // Sperren schließt den Plan wieder. Die Datei bleibt.
        kalt.sperren()
        zugang()
        XCTAssertFalse(mappe.bereit)
        XCTAssertTrue(mappe.plan.punkte.isEmpty)
        let wieder = Tagesmappe()
        wieder.laden()
        XCTAssertEqual(wieder.plan.offen.map(\.titel),["Planprobe gestern","Planprobe spät"])
        // Eine andere Kopplung sieht diesen Plan nicht.
        Merker.probe = Kopplung(adresse: "", fingerabdruck: "", geraet: id + "x", bestaetigt: true, laufnummer: 0)
        let fremd = Tagesmappe()
        fremd.laden()
        XCTAssertTrue(fremd.plan.punkte.isEmpty)
    }

    #endif

    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    // Netz-Rückkehr im lokalen Aufgabenmodus: kein stiller Abgleich, ein verständlicher nächster Schritt,
    // Abgleich erst nach derselben Anmeldung mit Face ID wie sonst. Alle Daten sind erfunden.
    private func rueckkehrArten(_ l: TestLeitung) throws -> [String] {
        try l.nachrichten.map { n in
            let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(n.koerper.utf8)) as? [String:Any])
            return (obj["art"] as? String ?? "?") + ":" + (obj["schluessel"] as? String ?? "?")
        }
    }
    private func rueckkehrBasis(_ status: String, fassung: String, folge: Int = 1) -> String {
        let daten = #""hausFest":true,"aufgabenVersion":1,"folgeAufgaben":FOLGE,"aufgaben":[{"platz":"probe","titel":"Testpflanze","status":"STATUS","ergebnis":"","quelle":"","anbieter":"","fassung":"FASSUNG"}]"#
            .replacingOccurrences(of:"FOLGE",with:String(folge))
            .replacingOccurrences(of:"STATUS",with:status)
            .replacingOccurrences(of:"FASSUNG",with:fassung)
        return basis.replacingOccurrences(of:#""aufgaben":[]"#,with:daten)
    }
    @MainActor
    private func rueckkehrStart(_ l: TestLeitung, haken: Bool = true) async throws -> (Nova, URL, Eigenstand) {
        let id = "Rueckkehr" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let n = Nova(simuliertMit:l,testbindung:id)
        l.antworten = [nil]
        await n.anmelden()
        XCTAssertEqual(n.stand,.nichtErreichbar)
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.nurAufgaben)
        if haken { XCTAssertTrue(n.lokalAbhaken(a)) }
        return (n,datei,a)
    }

    @MainActor
    func testNetzRueckkehrSendetLokalNichts() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        XCTAssertTrue(n.lokalerSchritt.contains("offline"))
        XCTAssertTrue(n.lokalerSchritt.contains("Deine Änderung bleibt auf diesem iPhone"))
        let vorher = l.nachrichten.count
        // Auch mit bereitliegenden Antworten darf die Rückkehr des Netzes allein nichts auslösen.
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        await n.netzZurueck()
        await n.netzZurueck()
        await n.abgleichen()
        XCTAssertEqual(l.nachrichten.count,vorher,"Ohne Anmeldung darf nichts gesendet werden")
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.netzWiederDa)
        XCTAssertTrue(n.lokalerSchritt.contains("wieder Netz"))
        XCTAssertTrue(n.lokalerSchritt.contains("Face ID"))
        XCTAssertTrue(n.lokalerSchritt.contains("deine Änderung"))
        XCTAssertFalse(n.lokalerSchritt.contains("Testpflanze"),"Kein Aufgabentitel im Hinweis")
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(n.buch?.ausgang.first?.phase,"lokal")
        // Fällt das Netz wieder weg, verschwindet die Aufforderung.
        n.netzVerloren()
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertTrue(n.lokalerSchritt.contains("offline"))
        // Sperren räumt den Hinweis weg, die Änderung bleibt in der Datei.
        await n.netzZurueck()
        n.sperren()
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)
        // Gesperrt und ohne lokale Öffnung gibt es keinen Seiteneinstieg.
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher)
    }

    @MainActor
    func testNetzRueckkehrAbgleichNurNachAnmeldung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        let vorher = l.nachrichten.count
        await n.netzZurueck()
        let nummer = try XCTUnwrap(n.buch?.ausgang.first?.nummer)
        let beleg = #"{"ok":true,"grund":"ok","daten":{"nummer":"NUMMER","status":"gespeichert"}}"#.replacingOccurrences(of:"NUMMER",with:nummer)
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen,beleg,rueckkehrBasis("fertig",fassung:"zwei",folge:2)]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(n.stand,.verbunden)
        XCTAssertNotNil(n.basis)
        XCTAssertEqual(n.buch?.ausgang.count,0)
        XCTAssertEqual(n.buch?.liste.first?.status,"fertig")
        XCTAssertTrue(n.lokaleAntwort.contains("Vom Nova-Server bestätigt"))
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,0)
        // Reihenfolge: Die Änderung geht erst nach der Anmeldung mit dem Freigabeschlüssel hinaus, genau einmal.
        let arten = Array(try rueckkehrArten(l).dropFirst(vorher))
        XCTAssertEqual(arten,["basis_anfrage:geraet","basis_start:freigabe","verlauf_holen:geraet","fragen_holen:geraet","basis_posten:geraet","basis_lesen:geraet"])
        let post = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(l.nachrichten[vorher+4].koerper.utf8)) as? [String:Any])
        let inhalt = try XCTUnwrap(post["inhalt"] as? [String:Any])
        XCTAssertEqual(inhalt["sitzung"] as? String,"probe","Nur mit der frischen Sitzung")
        XCTAssertEqual(inhalt["nummer"] as? String,nummer)
        XCTAssertEqual(inhalt["modus"] as? String,"setzen")
    }

    @MainActor
    func testNetzRueckkehrOhneServerBleibtLokal() async throws {
        let l = TestLeitung()
        let (n,datei,a) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        // 1. Das iPhone hat Netz, der Nova-Server antwortet nicht.
        var vorher = l.nachrichten.count
        l.antworten = [nil]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertFalse(n.basisLaedt)
        XCTAssertFalse(n.netzWiederDa)
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertTrue(n.lokaleAntwort.contains("noch nicht erreichbar"))
        XCTAssertTrue(n.lokaleAntwort.contains("bleibt auf diesem iPhone"))
        XCTAssertFalse(n.lokalAbhaken(a),"Kein zweiter Haken")
        // 2. Die Anmeldung wird nicht bestätigt (Kosten ungleich null): kein Wechsel, kein Abgleich.
        vorher = l.nachrichten.count
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins").replacingOccurrences(of:#""kosten":0"#,with:#""kosten":1"#)]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+2)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.lokaleAntwort.contains("nicht bestätigt"))
        // 3. Der Nova-Server lässt das Gerät nicht mehr zu: kein Abgleich, die Liste bleibt.
        vorher = l.nachrichten.count
        l.antworten = [#"{"ok":false,"grund":"geraet_gesperrt"}"#]
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertTrue(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertTrue(n.lokaleAntwort.contains("nicht mehr zu"))
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.first?.phase,"lokal")
        XCTAssertFalse(try rueckkehrArten(l).contains { $0.hasPrefix("basis_posten") })
    }

    @MainActor
    func testNetzRueckkehrSperreWaehrendAnmeldung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        let vorher = l.nachrichten.count
        // Die App geht während der Anmeldung in den Hintergrund: Die späte Antwort öffnet nichts mehr.
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        l.waehrendVersand = { n.sperren() }
        await n.lokalAnmelden()
        XCTAssertEqual(l.nachrichten.count,vorher+1)
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertNil(n.basis)
        XCTAssertNil(n.buch)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)
        XCTAssertEqual(n.ausstehendLokal,1)
    }

    @MainActor
    func testNetzRueckkehrKonfliktBleibtSichtbar() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l)
        defer { try? FileManager.default.removeItem(at:datei) }
        await n.netzZurueck()
        let nummer = try XCTUnwrap(n.buch?.ausgang.first?.nummer)
        // Zu Hause wurde die Aufgabe inzwischen geändert. Der Dienst meldet die Abweichung, nichts wird überschrieben.
        let beleg = #"{"ok":true,"grund":"ok","daten":{"nummer":"NUMMER","status":"konflikt"}}"#.replacingOccurrences(of:"NUMMER",with:nummer)
        let server = rueckkehrBasis("wartet",fassung:"drei",folge:2)
        l.antworten = [anfang,server,verlauf,fragen,beleg,server]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertEqual(n.buch?.ausgang.count,1)
        XCTAssertEqual(n.buch?.ausgang.first?.phase,"konflikt")
        XCTAssertEqual(n.basis?.aufgaben.first?.status,"wartet")
        XCTAssertTrue(n.buch?.hinweis.contains("Beide Fassungen bleiben erhalten") == true)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.first?.phase,"konflikt")
        XCTAssertEqual(try rueckkehrArten(l).filter { $0.hasPrefix("basis_posten") }.count,1)
    }

    @MainActor
    func testNetzRueckkehrOhneAenderung() async throws {
        let l = TestLeitung()
        let (n,datei,_) = try await rueckkehrStart(l,haken:false)
        defer { try? FileManager.default.removeItem(at:datei) }
        XCTAssertTrue(n.lokalerSchritt.contains("Sobald du wieder Netz hast"))
        await n.netzZurueck()
        XCTAssertTrue(n.lokalerSchritt.contains("Stand vom Nova-Server"))
        let vorher = l.nachrichten.count
        l.antworten = [anfang,rueckkehrBasis("offen",fassung:"eins"),verlauf,fragen]
        await n.lokalAnmelden()
        XCTAssertFalse(n.nurAufgaben)
        XCTAssertEqual(Array(try rueckkehrArten(l).dropFirst(vorher)),["basis_anfrage:geraet","basis_start:freigabe","verlauf_holen:geraet","fragen_holen:geraet"])
    }

    // Ein offline gesetzter Haken darf durch „Gerät neu verbinden“ nicht still verloren gehen.
    // Vor der Korrektur trennte entkoppeln() ohne Hinweis und löschte die Schlüssel für den Abgleich.
    @MainActor
    func testTrennenVerliertKeinenHaken() async throws {
        let l = TestLeitung()
        let id = "Trennprobe" + UUID().uuidString.replacingOccurrences(of:"-",with:"")
        let datei = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at:datei) }
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let n = Nova(simuliertMit:l,testbindung:id)
        XCTAssertEqual(n.ausstehendLokal,0)
        XCTAssertNil(n.trennWarnung)
        l.antworten = [nil]
        await n.anmelden()
        n.testPruefen = { $0 == "Gesicht" }
        await n.lokalOeffnen()
        XCTAssertTrue(n.lokalAbhaken(a))
        XCTAssertFalse(n.lokalAbhaken(a), "Derselbe Haken ein zweites Mal")
        XCTAssertEqual(n.ausstehendLokal,1)
        n.sperren()
        // Gesperrt und offline bleibt nur die Anzahl lesbar, kein Inhalt.
        XCTAssertNil(n.buch)
        XCTAssertEqual(n.ausstehendLokal,1)
        XCTAssertFalse(n.entkoppeln())
        XCTAssertTrue(n.gekoppelt)
        XCTAssertNotEqual(n.stand,.nichtGekoppelt)
        XCTAssertTrue(n.meldung?.contains("Eine Änderung liegt bisher nur auf diesem iPhone") == true)
        XCTAssertFalse(n.meldung?.contains("Testpflanze") == true)
        XCTAssertEqual(try Aufgabenbuch.lesen(datei).ausgang.count,1)

        // Nach einem Neustart gilt derselbe Schutz.
        let neu = Nova(simuliertMit:l,testbindung:id)
        XCTAssertEqual(neu.ausstehendLokal,1)
        XCTAssertFalse(neu.entkoppeln())
        XCTAssertTrue(neu.gekoppelt)
        // Nur die ausdrückliche Entscheidung trennt. Die lokale Datei wird dabei nicht gelöscht.
        XCTAssertTrue(neu.entkoppeln(trotzAusstehend:true))
        XCTAssertFalse(neu.gekoppelt)
        XCTAssertEqual(neu.stand,.nichtGekoppelt)
        let danach = try Aufgabenbuch.lesen(datei)
        XCTAssertEqual(danach.ausgang.count,1)
        XCTAssertEqual(danach.liste.first?.status,"fertig")

        // Eine unlesbare Ablage ist ungeklärt und nie „nichts offen“.
        let kaputt = Nova(simuliertMit:l,testbindung:id)
        try Data("{".utf8).write(to:datei)
        XCTAssertNil(kaputt.ausstehendLokal)
        XCTAssertFalse(kaputt.entkoppeln())
        XCTAssertTrue(kaputt.gekoppelt)
        XCTAssertTrue(kaputt.meldung?.contains("nicht lesen") == true)

        // Ohne lokale Ablage und mit abgeglichenem Stand trennt der bisherige Weg direkt.
        try FileManager.default.removeItem(at:datei)
        XCTAssertEqual(kaputt.ausstehendLokal,0)
        XCTAssertTrue(kaputt.entkoppeln())
        XCTAssertFalse(kaputt.gekoppelt)
    }


    private func testZiel(_ a:Int,_ b:Int,_ d:Int = 17,_ port:Int = 8443) -> String {
        [a,b,22,d].map(String.init).joined(separator:".") + ":" + String(port)
    }
    private func heimBild() -> Koppelbild? {
        let text = ["nova-wlan1", testZiel(192,168),String(repeating:"b",count:64),String(repeating:"a",count:32)].joined(separator:"/")
        return Koppelbild.auswahl(text,heimWLAN:true)
    }

    func testZielGrenzenUndAltbestand() async throws {
        for (a,b) in [(10,0),(10,255),(172,16),(172,31),(192,168)] {
            XCTAssertTrue(Koppelbild.istHeimziel(testZiel(a,b)))
            XCTAssertFalse(Koppelbild.istAdresse(testZiel(a,b)))
        }
        for (a,b) in [(172,15),(172,32),(192,169),(100,64),(127,0),(169,254),(224,1),(8,8),(10,256)] {
            XCTAssertFalse(Koppelbild.istHeimziel(testZiel(a,b)))
        }
        let z = testZiel(10,1)
        for falsch in [testZiel(10,2,0),testZiel(10,2,255),testZiel(10,2,3,65536),testZiel(10,2,3,0),
                       "0"+z,z+"\n",z+"/n",z+"?","https://"+z,z+"@test",z+"#","::1",z.replacingOccurrences(of:"1",with:"１")] {
            XCTAssertFalse(Koppelbild.istHeimziel(falsch))
        }
        let pin=String(repeating:"b",count:64), code=String(repeating:"a",count:32)
        func text(_ prefix:String,_ ziel:String)->String { [prefix,ziel,pin,code].joined(separator:"/") }
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z),heimWLAN:false))
        XCTAssertNil(Koppelbild.auswahl(text("nova1",z),heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",testZiel(100,64)),heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z)+" ",heimWLAN:true))
        XCTAssertNil(Koppelbild.auswahl(text("nova-wlan1",z).uppercased(),heimWLAN:true))
        let old = try XCTUnwrap(Koppelbild.lesen(text("nova1",testZiel(100,64))))
        let alt = Kopplung(adresse:old.adresse,fingerabdruck:pin,geraet:"probe",bestaetigt:true,laufnummer:3)
        let daten = try JSONEncoder().encode(alt)
        XCTAssertFalse(String(decoding:daten,as:UTF8.self).contains("heimWLAN"))
        XCTAssertTrue(try JSONDecoder().decode(Kopplung.self,from:daten).erlaubt)
        var fremd = alt
        fremd.adresse = z
        XCTAssertFalse(fremd.erlaubt)
        #if HEIMWLAN_PROBE
        XCTAssertNotNil(heimBild())
        #else
        XCTAssertNil(heimBild())
        fremd.heimWLAN = true
        XCTAssertFalse(fremd.erlaubt)
        #endif
    }

    func testHeimwegOhneAusweichen() async throws {
        XCTAssertTrue(Heimweg.wlan(verfuegbar:true,wifi:true,mobil:false,anders:false))
        for (da,w,m,a) in [(false,true,false,false),(true,false,true,false),(true,true,true,false),(true,true,false,true)] {
            XCTAssertFalse(Heimweg.wlan(verfuegbar:da,wifi:w,mobil:m,anders:a))
        }
        #if HEIMWLAN_PROBE
        let bild = try XCTUnwrap(heimBild())
        let peer = Kopplung(adresse:bild.adresse,fingerabdruck:bild.fingerabdruck,geraet:"probe",bestaetigt:true,heimWLAN:true,laufnummer:1)
        let n = Nachricht(koerper:"Probe",unterschrift:"")
        let r = try Heimweg.anfrage(n,an:peer)
        XCTAssertFalse(r.allowsCellularAccess)
        XCTAssertEqual(r.httpMethod,"POST")
        let url = try XCTUnwrap(r.url), host = try XCTUnwrap(url.host)
        XCTAssertEqual(url.scheme,"https")
        XCTAssertEqual(url.path,"/n")
        XCTAssertFalse(peer.zielPasst(host:host,port:8444,abdruck:bild.fingerabdruck))
        XCTAssertFalse(peer.zielPasst(host:host,port:8443,abdruck:String(repeating:"c",count:64)))
        XCTAssertFalse(peer.zielPasst(host:"fremd",port:8443,abdruck:bild.fingerabdruck))
        for status in [200,301,302,307,308,401] {
            let ans = try XCTUnwrap(HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil))
            XCTAssertEqual(Heimweg.antwort(ans,fuer:url),status==200)
            XCTAssertFalse(Heimweg.antwort(ans,fuer:url.appendingPathComponent("anders")))
        }
        #endif
    }

    @MainActor
    func testWLANOfflineNachAblehnung() async throws {
        #if HEIMWLAN_PROBE
        final class NurProbe: Heimleitung {
            var alt = 0
            var direkt = 0
            var fremd = false
            var abgewiesen = 0
            func sende(_ n:Nachricht,an adresse:String,fingerabdruck:String) async throws -> Data {
                alt += 1
                throw VerbindungsFehler.adresse
            }
            func sendeHeim(_ n:Nachricht,an ziel:Kopplung) async throws -> Data {
                direkt += 1
                let r = try Heimweg.anfrage(n,an:ziel)
                if fremd, let host = r.url?.host, let port = r.url?.port {
                    guard ziel.zielPasst(host:host,port:port,abdruck:String(repeating:"c",count:64)) else {
                        abgewiesen += 1
                        throw VerbindungsFehler.adresse
                    }
                    XCTFail("Fremde Gegenstelle akzeptiert")
                }
                throw URLError(.notConnectedToInternet)
            }
        }
        let l = NurProbe()
        let id = UUID().uuidString
        let datei = try Aufgabenbuch.datei(id)
        var b = Aufgabenbuch()
        let a = Eigenstand(platz:"probe",titel:"Testpflanze",status:"offen",tag:"",uhr:"",version:"eins")
        b.liste = [a]
        try b.speichern(datei)
        let bild = try XCTUnwrap(heimBild())
        for nr in 1...3 {
            l.fremd = nr == 3
            let n = Nova(simuliertMit:l,testbindung:id)
            n.testWLAN(bild)
            await n.anmelden()
            XCTAssertEqual(n.stand,.nichtErreichbar)
            XCTAssertTrue(n.stand.satz.contains("Offline"))
            XCTAssertNil(n.buch)
            n.testPruefen = { $0 == "Gesicht" }
            await n.lokalOeffnen()
            XCTAssertTrue(n.nurAufgaben)
            if nr == 1 { XCTAssertTrue(n.lokalAbhaken(a)) }
            XCTAssertEqual(n.buch?.liste.first?.status,"fertig")
            XCTAssertEqual(n.buch?.ausgang.count,1)
            await n.abgleichen()
            XCTAssertEqual(l.alt,0)
            XCTAssertEqual(l.direkt,nr)
            XCTAssertEqual(l.abgewiesen,nr == 3 ? 1 : 0)
            n.sperren()
        }
        #else
        XCTAssertNil(heimBild())
        #endif
    }

    #endif

    @MainActor
    func testOeffnenLaedtNurEinmalManuellUndNachAbbruchImmer() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [anfang, basis, verlauf, fragen, verlauf, fragen, nil, verlauf, fragen]
        await app.anmelden()
        await app.auffrischen(automatisch: true)
        XCTAssertEqual(leitung.nachrichten.count, 4)
        await app.auffrischen()
        XCTAssertEqual(leitung.nachrichten.count, 6)
        await app.auffrischen()
        await app.auffrischen(automatisch: true)
        XCTAssertEqual(leitung.nachrichten.count, 9)
        XCTAssertNil(app.meldung)
    }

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
    // Eine vollständige leere Liste enthält wie im Dienst auch die Aufträge und Abschlüsse.
    let fragen = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[]}}"#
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
    func testFunklochVorUndNachFreigabe() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, anfang, nil]
        await app.anmelden()
        XCTAssertNil(app.basis)
        await app.netzZurueck()
        XCTAssertEqual(leitung.nachrichten.count, 3)
        await app.netzZurueck()
        XCTAssertEqual(leitung.nachrichten.count, 3)
        XCTAssertNil(app.basis)
    }

    @MainActor
    func testRueckkehrVorFaceID() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        leitung.antworten = [nil, anfang, basis, verlauf, fragen,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.anmelden()
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        await app.netzZurueck()
        XCTAssertNotNil(app.basis)
        XCTAssertEqual(leitung.nachrichten.count, 6)
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
    }

    @MainActor
    func testLangesDiktatMitVierAbschnitten() async {
        let app = Nova(simuliertMit: TestLeitung())
        var diktat = DiktatVerlauf()
        var bloecke: [String] = []
        for abschnitt in 0..<4 {
            var woerter: [String] = []
            for index in 1...120 { woerter.append("Wort" + String(abschnitt * 120 + index)) }
            bloecke.append(woerter.joined(separator: " "))
        }
        for block in bloecke {
            diktat.uebernehmen(block, von: 0, bis: 43)
            diktat.uebernehmen("")
            diktat.naechsterAbschnitt(mitUeberlappung: false)
        }
        app.chatEntwurf = diktat.text
        app.sperren()
        XCTAssertEqual(app.chatEntwurf, bloecke.joined(separator: " "))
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
    func testKeinWegFuerBrowserAnmeldung() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        let vorher = leitung.nachrichten.count
        for art in ["anmelden_start", "browser_anmelden", "anmelden", "text", "taste", "feld_pruefen"] {
            let ok = await app.browserEingabe(art, text: "Erfundene Eingabe")
            XCTAssertFalse(ok)
        }
        XCTAssertEqual(leitung.nachrichten.count, vorher)
        // Runde 3, verschärft: „feldtext“ sendet gar nichts mehr. Vorher ging die Feldprüfung als eine Nachricht hinaus.
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{}}"#]
        let ok = await app.browserEingabe("feldtext", text: "Nur ein Beispiel")
        XCTAssertFalse(ok)
        XCTAssertEqual(leitung.nachrichten.count, vorher)
    }

    @MainActor
    func testOhneVerbindungKeinVersand() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, verbunden: false)
        XCTAssertFalse(app.senden("Probe", gesprochen: false))
        XCTAssertTrue(leitung.nachrichten.isEmpty)
    }

    private func testLicht(_ name: String, _ an: Bool, art: String = "licht") -> String {
        #"{"kennung":"\#(name)","name":"\#(name)","art":"\#(art)","an":\#(an),"erreichbar":true}"#
    }

    private func lichtAntwort(_ name: String, _ an: Bool) -> String {
        #"{"ok":true,"grund":"ok","daten":{"geraet":\#(testLicht(name, an))}}"#
    }

    private func lichtStand(_ links: Bool, _ rechts: Bool, raum: String = "Wohnen", doppelt: Bool = false) -> String {
        let dose = testLicht(doppelt ? "links" : "dose", false, art: "steckdose")
        let lampe = [testLicht("links", links), testLicht("rechts", rechts), dose,
                     testLicht("film", false, art: "szene")].joined(separator: ",")
        return #"{"ok":true,"grund":"ok","daten":{"raeume":[{"name":"\#(raum)","geraete":[\#(lampe)]},{"name":"Küche","geraete":[\#(testLicht("herd", true))]}],"hinweis":"","lampen_ohne_nachfrage":false}}"#
    }

    private func schaltauftraege(_ leitung: TestLeitung) throws -> [HausSchalten] {
        try leitung.nachrichten.compactMap { nachricht -> HausSchalten? in
            let daten = Data(nachricht.koerper.utf8)
            let kopf = try JSONDecoder().decode(Koerper<Leer>.self, from: daten)
            guard kopf.art == .hausSchalten else { return nil }
            XCTAssertEqual(kopf.schluessel, .freigabe)
            return try JSONDecoder().decode(Koerper<HausSchalten>.self, from: daten).inhalt
        }
    }

    @MainActor
    private func raumProbe(_ stand: String, stunde: Int = 12) async throws -> (Nova, TestLeitung, RaumSchaltung) {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, raumUhr: { Date(timeIntervalSince1970: Double(86400 + stunde * 3600)) })
        await mitHausSchutz(app, leitung)
        leitung.antworten = [stand]
        await app.hausLaden()
        let plan = try XCTUnwrap(RaumSchaltung(.wohnen, in: app.raeume ?? []))
        return (app, leitung, plan)
    }

    @MainActor
    func testHausZeigtErsteBestaetigteLampeSchonVorDerZweiten() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus, lichtAntwort("links", true), lichtAntwort("rechts", true), lichtStand(true, true)]
        var zwischenstand: String?
        leitung.waehrendVersand = {
            leitung.waehrendVersand = {
                XCTAssertEqual(app.hausKachel("links")?.an, false)
                leitung.waehrendVersand = {
                    zwischenstand = app.raeume?.first.map(HausRegeln.raumstand)
                    XCTAssertEqual(app.schaltetGerade, 1)
                }
            }
        }
        await app.raumSchalten(plan)
        XCTAssertEqual(zwischenstand, "1 von 2 an")
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle an")
    }

    @MainActor
    func testHausSpaeteLesungUeberschreibtDenSchaltbelegNicht() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        let links = try XCTUnwrap(plan.lampen.first)
        leitung.antworten = [lichtAntwort("links", true), aus]
        leitung.waehrendVersand = {
            leitung.waehrendVersand = {
                await app.schalten(links, plan.wunsch)
                await app.hausLaden(leise: true)
            }
            await app.schalten(links, plan.wunsch)
        }
        await app.hausLaden(leise: true)
        XCTAssertEqual(app.hausKachel("links")?.an, true)
        XCTAssertEqual(try schaltauftraege(leitung).count, 1)
        XCTAssertEqual(app.schaltetGerade, 0)
        // Ein externer Taster kann den Zustand danach wieder ändern.
        leitung.antworten = [aus]
        await app.hausLaden(leise: true)
        XCTAssertEqual(app.hausKachel("links")?.an, false)
    }

    @MainActor
    func testHausEinzeltippFehlerUndNachtruhe() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        let links = try XCTUnwrap(plan.lampen.first)
        leitung.antworten = [lichtAntwort("links", false), lichtAntwort("herd", true)]
        await app.schalten(links, plan.wunsch)
        XCTAssertEqual(app.hausKachel("links")?.an, false)
        XCTAssertNotNil(app.meldung)
        await app.schalten(links, plan.wunsch)
        XCTAssertNil(app.hausZeit)
        XCTAssertNotNil(app.hausHinweis)
        XCTAssertEqual(try schaltauftraege(leitung).count, 2)
        let (nacht, nachts, _) = try await raumProbe(aus, stunde: 1)
        await nacht.schalten(links, plan.wunsch)
        XCTAssertTrue(try schaltauftraege(nachts).isEmpty)
    }

    @MainActor
    func testHausDrosselungStopptWeitereLesungen() async throws {
        let (app, leitung, _) = try await raumProbe(lichtStand(false, false))
        leitung.antworten = [#"{"ok":false,"grund":"zu_viele_nachrichten"}"#]
        await app.hausLaden(leise: true)
        XCTAssertNil(app.hausZeit)
        XCTAssertTrue(app.hausHinweis?.contains("Minute") == true)
        let vorher = leitung.nachrichten.count
        await app.hausLaden(leise: true)
        await app.hausLaden()
        XCTAssertEqual(leitung.nachrichten.count, vorher)
    }

    @MainActor
    func testRaumlichtHinUndZurueckMitKontrolle() async throws {
        let aus = lichtStand(false, false)
        let an = lichtStand(true, true)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus, lichtAntwort("links", true), lichtAntwort("rechts", true), an]
        await app.raumSchalten(plan)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle an")
        let zurueck = try XCTUnwrap(RaumSchaltung(.wohnen, in: app.raeume ?? []))
        leitung.antworten = [an, lichtAntwort("links", false), lichtAntwort("rechts", false), aus]
        await app.raumSchalten(zurueck)
        let befehle = try schaltauftraege(leitung)
        XCTAssertEqual(befehle.map(\.kennung), ["links", "rechts", "links", "rechts"])
        XCTAssertEqual(befehle.map(\.aktion), [.an, .an, .aus, .aus])
        XCTAssertTrue(befehle.allSatisfy { $0.wert == 0 })
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle aus")
        XCTAssertEqual(app.raeume?.last?.geraete.first?.an, true)
        XCTAssertNil(app.hausHinweis)
        XCTAssertEqual(app.schaltetGerade, 0)
    }

    @MainActor
    func testRaumlichtDoppeltippUndGemischterStand() async throws {
        let teil = lichtStand(true, false)
        let (app, leitung, plan) = try await raumProbe(teil)
        leitung.antworten = [teil, lichtAntwort("links", false), lichtStand(false, false)]
        leitung.waehrendVersand = {
            await app.raumSchalten(plan)
            await app.hausLaden()
        }
        await app.raumSchalten(plan)
        XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links"])
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle aus")
    }

    @MainActor
    func testRaumlichtFunklochNachAnnahmeOhneWiederholung() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        // Die Leitung zeichnet auch den letzten Befehl auf, dessen Antwort fehlt.
        leitung.antworten = [aus, lichtAntwort("links", true), nil]
        await app.raumSchalten(plan)
        XCTAssertNil(app.hausZeit)
        XCTAssertTrue(app.hausHinweis?.contains("1 von 2") == true)
        XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links", "rechts"])
        leitung.antworten = [lichtStand(true, true)]
        await app.hausLaden()
        XCTAssertEqual(try schaltauftraege(leitung).count, 2)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle an")
    }

    @MainActor
    func testRaumlichtFehlenderOderFalscherBelegStopptSofort() async throws {
        let aus = lichtStand(false, false)
        for antwort: String? in [nil, lichtAntwort("herd", true), lichtAntwort("links", false)] {
            let (app, leitung, plan) = try await raumProbe(aus)
            leitung.antworten = [aus, antwort]
            await app.raumSchalten(plan)
            XCTAssertEqual(try schaltauftraege(leitung).map(\.kennung), ["links"])
            XCTAssertTrue(app.hausHinweis?.contains("0 von 2") == true)
            XCTAssertNil(app.hausZeit)
        }
    }

    @MainActor
    func testRaumlichtAenderungDoppelteKennungUndNacht() async throws {
        let aus = lichtStand(false, false)
        for neu in [lichtStand(true, false), lichtStand(false, false, raum: "Essen"),
                    lichtStand(false, false, doppelt: true)] {
            let (app, leitung, plan) = try await raumProbe(aus)
            leitung.antworten = [neu]
            await app.raumSchalten(plan)
            XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
            XCTAssertNotNil(app.meldung)
            if neu == lichtStand(false, false, doppelt: true) { XCTAssertNil(app.hausZeit) }
        }
        let (app, leitung, plan) = try await raumProbe(aus, stunde: 1)
        let vorher = leitung.nachrichten.count
        await app.raumSchalten(plan)
        XCTAssertEqual(leitung.nachrichten.count, vorher)
    }

    @MainActor
    func testRaumlichtSperrenBeendetDenAuftrag() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus, lichtAntwort("links", true)]
        leitung.waehrendVersand = { app.sperren() }
        await app.raumSchalten(plan)
        XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
        XCTAssertNil(app.raeume)
        XCTAssertEqual(app.schaltetGerade, 0)
    }

    @MainActor
    func testRaumlichtZurueckBeimLesenSendetKeinenAuftrag() async throws {
        let aus = lichtStand(false, false)
        let (app, leitung, plan) = try await raumProbe(aus)
        leitung.antworten = [aus]
        leitung.waehrendVersand = { withUnsafeCurrentTask { $0?.cancel() } }
        let tastendruck = Task { await app.raumSchalten(plan) }
        await tastendruck.value
        XCTAssertTrue(tastendruck.isCancelled)
        XCTAssertTrue(try schaltauftraege(leitung).isEmpty)
        XCTAssertEqual(app.schaltetGerade, 0)
        XCTAssertNil(app.hausHinweis)
    }

    @MainActor
    func testRaumlichtEndstandHatVorrang() async throws {
        let teil = lichtStand(true, false)
        let (app, leitung, plan) = try await raumProbe(teil)
        leitung.antworten = [teil, lichtAntwort("links", false), lichtStand(false, true)]
        await app.raumSchalten(plan)
        XCTAssertEqual(try schaltauftraege(leitung).count, 1)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "1 von 2 an")
        XCTAssertTrue(app.meldung?.contains("weicht") == true)
    }

    @MainActor
    func testSpaetererRaumstandBestaetigtAlleLampenOhneZweitenBefehl() async throws {
        let teil = lichtStand(true, false)
        let (app, leitung, plan) = try await raumProbe(teil)
        leitung.antworten = [teil, lichtAntwort("links", false), teil, lichtStand(false, true),
                             lichtStand(false, false)]
        await app.raumSchalten(plan)
        XCTAssertNotNil(app.meldung)
        await app.hausLaden(leise: true)
        XCTAssertNotNil(app.meldung)
        await app.hausLaden(leise: true)
        XCTAssertNil(app.meldung)
        XCTAssertEqual(app.raeume?.first.map(HausRegeln.raumstand), "Alle aus")
        XCTAssertEqual(try schaltauftraege(leitung).count, 1)
    }

    @MainActor
    func testNurPassendeLichtwarnungVerschwindetBeiSpaetererBestaetigung() async throws {
        for andereMeldung in [false, true] {
            let (app, leitung, plan) = try await raumProbe(lichtStand(false, false))
            let links = try XCTUnwrap(app.hausKachel("links"))
            leitung.antworten = [lichtAntwort("links", false), lichtStand(false, true), lichtStand(true, true)]
            await app.schalten(links, plan.wunsch)
            let warnung = try XCTUnwrap(app.meldung)
            await app.hausLaden(leise: true)
            XCTAssertEqual(app.meldung, warnung)
            if andereMeldung { app.meldung = "Die Aufgabe fehlt." }
            await app.hausLaden(leise: true)
            XCTAssertEqual(app.meldung, andereMeldung ? "Die Aufgabe fehlt." : nil)
            XCTAssertEqual(app.hausKachel("links")?.an, true)
            XCTAssertEqual(try schaltauftraege(leitung).count, 1)
        }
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
    func testKeineAltenHauswerteNachAusfall() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"messwerte":[{"art":"temperatur","name":"Probe","raum":"Test","wert":"20"}],"raeume":[],"hinweis":"","lampen_ohne_nachfrage":false}}"#, nil]
        await app.hausLaden()
        XCTAssertEqual(app.messungen.count, 1)
        XCTAssertNotNil(app.hausZeit)
        await app.hausLaden(leise: true)
        XCTAssertTrue(app.messungen.isEmpty)
        XCTAssertNil(app.hausZeit)
        XCTAssertNotNil(app.hausHinweis)
        XCTAssertEqual(leitung.nachrichten.count, 6)
    }

    @MainActor
    func testStandFehltNachVerlust() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [#"{"ok":true,"grund":"ok","daten":{"projekte":[],"stand":{"aktualisiert":"17.12.2026 10:00","veraltet":false}}}"#, nil]
        await app.projekteLaden()
        XCTAssertEqual(app.gesamtstand?.vollstaendig, false)
        await app.projekteLaden()
        XCTAssertNil(app.gesamtstand)
        XCTAssertNil(app.projekte)
        XCTAssertNotNil(app.meldung)
    }

    @MainActor
    func testMitteilungenBrauchenBeleg() async {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil, #"{"ok":true,"grund":"ok","daten":{}}"#]
        await app.pushAnmelden("Probe")
        XCTAssertTrue(app.pushStatus.contains("noch nicht bestätigt"))
        await app.pushAnmelden("Probe")
        XCTAssertTrue(app.pushStatus.contains("Eine Zustellung"))
        app.sperren()
        XCTAssertTrue(app.pushStatus.contains("offen"))
    }

    @MainActor
    func testAngenommenOhneAntwortNurLesenBisBeleg() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung, raumUhr: { Date(timeIntervalSince1970: 1000) })
        app.testPruefen = { _ in true }
        let offen = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[{"nummer":"probe","pruefwert":"wert","laeuft_ab_in":300,"was":"Probe","warum":"","fertig_wenn":"","original":"Testauftrag","fassung":1,"bis":1300,"eingefuegt":false}],"abschluesse":[]}}"#
        let fertig = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[{"nummer":"probe","entscheidung":"ja"}]}}"#
        leitung.antworten = [anfang, basis, verlauf, offen, nil, verlauf, fertig]
        await app.anmelden()
        let karte = try XCTUnwrap(app.auftragskarte)
        await app.auftragBeantworten(karte, ja: true)
        XCTAssertTrue(app.auftragsliste.gesperrt(karte))
        await app.auftragBeantworten(karte, ja: true)
        XCTAssertEqual(leitung.nachrichten.count, 5)
        await app.auffrischen(automatisch: true)
        XCTAssertNil(app.auftragskarte)
        XCTAssertFalse(app.auftragsliste.wartet)
        XCTAssertTrue(app.auftragsliste.hinweis.contains("angekommen"))
        await app.auftragBeantworten(karte, ja: true)
        let arten = try leitung.nachrichten.dropFirst(4).map { nachricht -> String in
            let obj = try JSONSerialization.jsonObject(with: Data(nachricht.koerper.utf8)) as? [String: Any]
            return obj?["art"] as? String ?? ""
        }
        XCTAssertEqual(arten, ["auftrag_antwort", "verlauf_holen", "fragen_holen"])
    }

    @MainActor
    func testNurBestaetigteLeerung() async throws {
        let leitung = TestLeitung()
        let bindung = UUID().uuidString
        let app = Nova(simuliertMit: leitung, testbindung: bindung)
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"fremd"}}"#,
                             #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":false,"probe":"ECHO_PROBE"}}"#]
        for _ in 1...5 {
            await app.tagesblickSenden()
            XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        }
        let zweiterStart = Nova(simuliertMit: TestLeitung(), testbindung: bindung)
        XCTAssertEqual(zweiterStart.abgleich, "Bereinigung ausstehend")
        leitung.antworten = [verlauf, fragen, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.netzZurueck()
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
        let anzahl = leitung.nachrichten.count
        await app.tagesblickSenden()
        XCTAssertEqual(leitung.nachrichten.count, anzahl)
        let nachher = Nova(simuliertMit: TestLeitung(), testbindung: bindung)
        XCTAssertEqual(nachher.abgleich, "")
        let andere = Nova(simuliertMit: TestLeitung())
        XCTAssertEqual(andere.abgleich, "Bereinigung ausstehend")
        let pruefungen = leitung.nachrichten.compactMap {
            try? JSONDecoder().decode(Koerper<TagesblickSenden>.self, from: Data($0.koerper.utf8))
        }
        XCTAssertEqual(pruefungen.count, 6)
        XCTAssertEqual(Set(pruefungen.map { $0.inhalt.probe }).count, 6)
        await app.tagesblickSenden(manuell: true)
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        XCTAssertEqual(Nova(simuliertMit: TestLeitung(), testbindung: bindung).abgleich, "Bereinigung ausstehend")
    }

    @MainActor
    func testAltbestandOhneFreigabemerkerUndFunkloch() async throws {
        let leitung = TestLeitung()
        let app = Nova(simuliertMit: leitung)
        await mitHausSchutz(app, leitung)
        leitung.antworten = [nil]
        await app.tagesblickSenden()
        XCTAssertEqual(app.abgleich, "Bereinigung ausstehend")
        leitung.antworten = [verlauf, fragen, #"{"ok":true,"grund":"ok","daten":{"gespeichert":true,"geleert":true,"probe":"ECHO_PROBE"}}"#]
        await app.netzZurueck()
        XCTAssertEqual(app.abgleich, "Serverübersicht geleert")
        for stelle in [4, 7] {
            let paket = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(leitung.nachrichten[stelle].koerper.utf8)) as? [String:Any])
            let inhalt = try XCTUnwrap(paket["inhalt"] as? [String:Any])
            XCTAssertEqual(Set(inhalt.keys), ["probe"])
            XCTAssertEqual((inhalt["probe"] as? String)?.count, 32)
        }
    }

    @MainActor
    func testNurDirekteAntwortHatSprachfreigabe() async throws {
        let l = TestLeitung()
        let n = Nova(simuliertMit: l)
        let start = basis.replacingOccurrences(of: #""kosten":0"#, with: #""kosten":0,"hausFest":true,"fortsetzen":true"#)
        let alt = #"{"ok":true,"grund":"ok","daten":{"beitraege":[{"nr":0,"wer":"nova","text":"Zwölf","zeit":1},{"nr":1,"wer":"nova","text":"ProbeKalender","zeit":1},{"nr":2,"wer":"nova","text":"ProbeListe","zeit":2,"vorgang":"vorher"}],"mehr":false}}"#
        l.antworten = [anfang,start,alt,fragen]
        await n.anmelden()
        XCTAssertEqual(n.gespraech.beitraege.count, 3)
        for b in n.gespraech.beitraege {
            XCTAssertFalse(n.darfCedarLesen(b))
            _ = await n.vorlesen(b.text)
        }
        XCTAssertEqual(l.nachrichten.count, 4)
        l.antworten = [#"{"ok":true,"grund":"ok","daten":{"beitrag":{"nr":3,"wer":"nutzer","text":"Rechne","zeit":3,"vorgang":"ECHO_CHAT"},"antwort":{"nr":4,"wer":"nova","text":"Zwölf","zeit":4,"vorgang":"ECHO_CHAT"},"ausgefuehrt":false}}"#]
        n.chatEntwurf = "Rechne"
        XCTAssertTrue(n.senden("Rechne", gesprochen: true))
        for _ in 0..<120 {
            if n.unterwegs == nil { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let frisch = try XCTUnwrap(n.gespraech.beitraege.last)
        XCTAssertTrue(n.darfCedarLesen(frisch))
        XCTAssertEqual(frisch.text, "Zwölf")
        let frueher = try XCTUnwrap(n.gespraech.beitraege.first)
        XCTAssertEqual(frueher.text, frisch.text)
        _ = await n.vorlesen(frueher.text, antwort: frueher)
        XCTAssertEqual(l.nachrichten.count, 5)
        _ = await n.vorlesen(frisch.text, antwort: frisch)
        let roh = try XCTUnwrap(l.nachrichten.last)
        let paket = try JSONDecoder().decode(Koerper<VorleseWunsch>.self, from: Data(roh.koerper.utf8))
        XCTAssertEqual(paket.art, .basisVorlesen)
        XCTAssertEqual(paket.inhalt.text, "Zwölf")
        XCTAssertFalse(l.nachrichten.contains { $0.koerper.contains("ProbeListe") || $0.koerper.contains("ProbeKalender") })
        n.sperren()
        XCTAssertFalse(n.darfCedarLesen(frisch))
    }

    @MainActor
    func testKeineEntwarnungNachVerlorenerChatantwortUndNeuemStand() async throws {
        let l = TestLeitung()
        let nova = Nova(simuliertMit: l)
        await mitHausSchutz(nova, l)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let jetzt = try XCTUnwrap(format.date(from: "17.12.2026 10:00"))
        let leer = #"{"ok":true,"grund":"ok","daten":{"projekte":[],"stand":{"aktualisiert":"17.12.2026 10:00","veraltet":false,"fragen":{"zeit":"17.12. 09:59","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"17.12. 09:00","stufe":"ok","auffaellig":[]}}}}"#
        l.antworten = [leer, nil, leer, nil]
        await nova.projekteLaden()
        let anfang = try XCTUnwrap(nova.gesamtstand)
        XCTAssertTrue(nova.keineOffenenVorgaenge(anfang, am: jetzt))
        XCTAssertFalse(nova.keineOffenenVorgaenge(anfang, am: jetzt.addingTimeInterval(7201)))
        nova.chatEntwurf = "Beispiel"
        XCTAssertTrue(nova.senden("Beispiel", gesprochen: false))
        for _ in 0..<120 where nova.unterwegs != nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(nova.chatUngeklaert)
        await nova.projekteLaden()
        let stand = try XCTUnwrap(nova.gesamtstand)
        XCTAssertTrue(stand.frisch(am: jetzt))
        XCTAssertEqual(nova.stand, .verbunden)
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
        nova.chatEntwurf = "Anderes Thema"
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
        await nova.projekteLaden()
        XCTAssertNil(nova.gesamtstand)
        XCTAssertFalse(nova.keineOffenenVorgaenge(stand, am: jetzt))
    }

    func testPruefzeitUnabhaengigVomStand() throws {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let zeit = try XCTUnwrap(format.date(from: "01.01.2027 10:00"))
        func lesen(_ kurz: String) throws -> StandGesamt {
            let roh = #"{"aktualisiert":"01.01.2027 10:00","veraltet":false,"fragen":{"zeit":"01.01. 10:00","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"\#(kurz)","stufe":"ok","auffaellig":[]}}"#
            return try JSONDecoder().decode(StandGesamt.self, from: Data(roh.utf8))
        }
        let grenze = try lesen("30.12. 22:00")
        XCTAssertTrue(grenze.ohneBefund(am: zeit))
        XCTAssertTrue(grenze.frisch(am: zeit.addingTimeInterval(60)))
        XCTAssertFalse(grenze.ohneBefund(am: zeit.addingTimeInterval(60)))
        XCTAssertTrue(try lesen("31.12. 23:59").ohneBefund(am: zeit))
        for alt in ["30.12. 21:59", "01.01. 10:01", "30.02. 10:00", "", "Heute"] {
            XCTAssertFalse(try lesen(alt).ohneBefund(am: zeit))
        }
    }

    func testStandUnbekanntAltOderOffen() throws {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier:"Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        let zeit = try XCTUnwrap(format.date(from: "17.12.2026 10:00"))
        let roh = #"{"aktualisiert":"17.12.2026 10:00","veraltet":false,"fragen":{"zeit":"Heute","anzahl":0,"liste":[]},"auftraege":{"anzahl":0,"liste":[]},"wartet":0,"karten":{"anzahl":0,"liste":[]},"gesundheit":{"zeit":"Heute","stufe":"ok","auffaellig":[]}}"#
        func lesen(_ s: String) throws -> StandGesamt { try JSONDecoder().decode(StandGesamt.self, from: Data(s.utf8)) }
        let stand = try lesen(roh)
        XCTAssertTrue(stand.frisch(am: zeit))
        XCTAssertTrue(stand.ohneOffeneEintraege)
        XCTAssertFalse(stand.frisch(am: zeit.addingTimeInterval(7201)))
        XCTAssertFalse(stand.frisch(am: zeit.addingTimeInterval(-601)))
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: "false", with: "true")).frisch(am: zeit))
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: "ok", with: "unbekannt")).vollstaendig)
        for feld in ["fragen", "gesundheit", "auftraege", "karten", "wartet"] {
            XCTAssertFalse(try lesen(roh.replacingOccurrences(of: feld, with:"fehlt")).ohneOffeneEintraege)
        }
        XCTAssertFalse(try lesen(roh.replacingOccurrences(of: #""wartet":0"#, with:#""wartet":1"#)).ohneOffeneEintraege)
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
            XCTAssertEqual(leitung.nachrichten.count, 1)
            await app.beantworten(frage, ja: ja)
            XCTAssertEqual(leitung.nachrichten.count, 1)
            let erste = try XCTUnwrap(leitung.nachrichten.first)
            let daten = try JSONDecoder().decode(Koerper<FrageAntwort>.self, from: Data(erste.koerper.utf8))
            XCTAssertEqual(daten.inhalt.entscheidung, ja ? "ja" : "nein")
            XCTAssertEqual(daten.schluessel, ja ? .freigabe : .geraet)
        }
    }
}
#endif
