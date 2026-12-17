// Die Verbindung der App zu Nova (Auftrag 025): verpackt, unterschreibt, sendet und zeigt die Antwort.
// Diese Klasse entscheidet nichts. Was Nova darf und was geschaltet wird, prüft allein der Dienst auf dem Mini-PC.
// Gemerkt wird nur die Kopplung (Dienste/Schluessel.swift, „Merker“). Gespräch, Haus und Fragen leben nur im
// Arbeitsspeicher und kommen beim Öffnen frisch vom Mini-PC. Nichts wird protokolliert.
// Wann die App als verbunden gilt (Fund F1 der Sicherheit): nur, nachdem du das Fertig-Wort vom Mini-PC richtig
// eingetippt hast. Die App vergleicht es mit dem Wort, das sie selbst gerechnet hat. Was ein Server antwortet, zählt
// dafür nicht: Auch ein fremder Rechner könnte „in Ordnung“ sagen.
import SwiftUI
import CryptoKit

enum NovaFehler: Error {
    case nichtGekoppelt
    case nichtErreichbar
    case abgelehnt(Grund)
}

@MainActor
final class Nova: ObservableObject {
    @Published private(set) var stand: VerbindungsStand = .nichtGekoppelt
    @Published private(set) var gespraech = Gespraech()
    /// Der eigene Text, solange Nova noch nachdenkt. Danach steht er im Gespräch.
    @Published private(set) var unterwegs: String?

    // Ein geschütztes Entwurfsfach pro Kopplung. Ohne Anmeldung bleiben die Texte verdeckt.
    @Published var chatEntwurf = ""
    @Published var gedankenText = ""
    // Ältere Dienste lesen bei jeder freien Chatfrage auch das Haus.
    // Auf ihnen nur die getrennte, werkzeuglose Sortierfunktion verwenden.
    var nurSortieren: Bool { basis?.hausFest != true }
    private var direkterStart: Bool?

    func zumSortieren(_ roh: String, gesprochen: Bool) -> Bool {
        guard gekoppelt, let stand = basis, stand.eingeschraenkt != true, nurSortieren,
              !basisLaedt, unterwegs == nil, !Gespraech.bereinigt(roh).isEmpty,
              Gespraech.passt(roh), chatEntwurf == roh else { return false }
        guard gedankenArbeit == nil, gedankenText.isEmpty, gedankenKarte.punkte.isEmpty,
              gedankenKarte.frage.isEmpty, gedankenKarte.platz.isEmpty else {
            meldung = "Unter „Gedanken ordnen“ liegt schon etwas. Dein neuer Text bleibt hier."
            return false
        }
        gedankenText = roh
        chatEntwurf = ""
        meldung = nil
        direkterStart = gesprochen
        entwuerfeSichern()
        return true
    }

    func startAbholen() -> Bool? {
        defer { direkterStart = nil }
        return direkterStart
    }
    @Published var gedankenKarte = Entwurf()
    @Published var gedankenArbeit: Task<Void, Never>?
    @Published var davor: Entwurf?

    @Published private(set) var schreibHinweis = ""
    private var fachGeraet: String?
    @Published private var chatPruefung: ChatPruefung?
    var chatUngeklaert: Bool {
        unterwegs == nil && chatPruefung?.betrifft(chatEntwurf) == true
    }
    var nachAbbruchGeaendert: Bool { unterwegs == nil && chatPruefung != nil && !chatUngeklaert }
    var antwortGefunden: Bool {
        chatUngeklaert && chatPruefung?.passendeAntwort(gespraech.beitraege) == true
    }
    func chatAbschliessen() {
        guard antwortGefunden else { return }
        chatPruefung = nil
        chatEntwurf = ""
        entwuerfeSichern()
    }
    var schrift: Schreibstand { Schreibstand(chat: chatEntwurf, gedanken: gedankenText, karte: gedankenKarte, pruefung: chatPruefung) }

    private func entwuerfeOeffnen() {
        guard let geraet = kopplung?.geraet, !geraet.isEmpty, fachGeraet == nil else { return }
        do {
            if let alt = try Entwurfsfach.lesen(geraet), schrift.leer && !alt.leer {
                chatPruefung = alt.pruefung
                chatEntwurf = alt.chat
                gedankenText = alt.gedanken
                gedankenKarte = alt.karte
                schreibHinweis = "Entwurf zurückgeholt. Prüfe vor dem Senden, ob schon eine Antwort da ist."
            }
            fachGeraet = geraet
        } catch { schreibHinweis = "Ich kann den letzten Entwurf gerade nicht öffnen. Ich überschreibe ihn nicht." }
    }

    @discardableResult
    func entwuerfeSichern() -> Bool {
        guard let geraet = fachGeraet, geraet == kopplung?.geraet else { return false }
        do {
            try Entwurfsfach.sichern(schrift, fuer: geraet)
            if schrift.leer { schreibHinweis = "" }
            return true
        } catch {
            schreibHinweis = "Dein Entwurf ist gerade nur in der offenen App sicher."
            return false
        }
    }

    private func entwuerfeVerwerfen() {
        chatPruefung = nil
        chatEntwurf = ""
        gedankenText = ""
        gedankenKarte = Entwurf()
        davor = nil
        entwuerfeSichern()
        fachGeraet = nil
        schreibHinweis = ""
    }
    @Published private(set) var vorschlag: Vorschlag?
    @Published private(set) var auftragskarte: AuftragKarte?
    @Published private(set) var raeume: [Raum]?
    @Published private(set) var hausHinweis: String?
    @Published private(set) var messungen: [HausMessung] = []
    @Published private(set) var fragen: [Frage] = []
    @Published private(set) var weggelegt: [Frage] = []
    private var kartenstatus = Kartenstatus()
    private var kartenKonto: String?
    private var antwortet = Set<String>()

    private func kartenLaden() {
        guard let geraet = kopplung?.geraet, kartenKonto != geraet else { return }
        kartenKonto = geraet
        kartenstatus = Kartenstatus.lesen(geraet)
    }

    private func kartenZeigen(_ neu: [Frage]) {
        kartenLaden()
        let liste = kartenstatus.filtern(neu)
        fragen = liste.offen
        weggelegt = liste.weg
    }

    func weglegen(_ karte: Frage) {
        guard fragen.contains(karte), !antwortet.contains(karte.kennung) else { return }
        kartenstatus.weglegen(karte)
        kartenstatus.sichern(kartenKonto)
        kartenZeigen(fragen + weggelegt)
    }

    func kartenZurueckholen() {
        kartenstatus.zurueckholen()
        kartenstatus.sichern(kartenKonto)
        kartenZeigen(fragen + weggelegt)
    }

    func vorschlagAusblenden(_ alt: Vorschlag) {
        if vorschlag == alt { vorschlag = nil }
    }

    func auftragAusblenden(_ alt: AuftragKarte) {
        if auftragskarte == alt { auftragskarte = nil }
    }

    private func erledigt(_ karte: Frage) {
        kartenLaden()
        kartenstatus.erledigen(karte)
        kartenstatus.sichern(kartenKonto)
        kartenZeigen(fragen + weggelegt)
    }

    private func kartenSchliessen() {
        fragen = []
        weggelegt = []
        antwortet = []
        kartenstatus = Kartenstatus()
        kartenKonto = nil
    }
    @Published private(set) var projekte: [Projekt]?
    @Published private(set) var gesamtstand: StandGesamt?
    /// Ein Satz, wenn zuletzt etwas nicht geklappt hat. Die Oberfläche zeigt ihn und räumt ihn weg.
    @Published var meldung: String?

    private let verbindung: Verbindung
    private var kopplung: Kopplung?
    /// Das laufende Koppeln mit dem selbst gerechneten Fertig-Wort. Nur im Arbeitsspeicher, nie angezeigt, nie gesendet.
    private var versuch: Koppelversuch?
    private var frischtAuf = false

    init(verbindung: Verbindung = NetzVerbindung()) {
        self.verbindung = verbindung
        if let gemerkt = Merker.lesen(), gemerkt.bestaetigt, Koppelbild.istAdresse(gemerkt.adresse) {
            kopplung = gemerkt
            stand = .verbunden
        } else {
            Merker.entfernen()                                   // ein halbes Koppeln gilt nach einem Neustart nicht
        }
    }

    #if APP_TESTS && targetEnvironment(simulator)
    // Nur im Simulator-Testlauf. Die In-Memory-Leitung besitzt keinen echten Endpunkt.
    private var simulation = false
    init(simuliertMit leitung: Verbindung, verbunden: Bool = true) {
        verbindung = leitung
        simulation = true
        if verbunden {
            kopplung = Kopplung(adresse: "", fingerabdruck: "", geraet: "", bestaetigt: true, laufnummer: 0)
            stand = .verbunden
        }
    }
    #endif

    var gekoppelt: Bool { kopplung?.bestaetigt == true }

    // MARK: Persönlicher Bereich. Ein Wechsel in den Hintergrund beendet die Sitzung.
    @Published private(set) var basis: MeineBasis?
    @Published private(set) var basisLaedt = false
    @Published private(set) var basisMeldung = ""
    @Published private(set) var laeuftAb = false
    private var anmeldung = 0

    // Die Systemabfrage kann die App kurz inaktiv machen. Nur ein echter Wechsel
    // in den Hintergrund erlaubt beim nächsten Öffnen wieder einen automatischen Versuch.
    private var startAnmeldungOffen = true

    @discardableResult
    func beimOeffnenAnmelden() -> Task<Void, Never>? {
        guard startAnmeldungOffen, gekoppelt, basis == nil, !basisLaedt else { return nil }
        startAnmeldungOffen = false
        let start = anmeldung
        return Task { [weak self] in
            guard let self, self.anmeldung == start, !Task.isCancelled else { return }
            await self.anmelden()
        }
    }


    // Kein Verlauf, keine Kontakte und kein Kalender. Nur die aktive Karte.
    func vorlesen(_ text: String) async -> SprachAntwort {
        let ersatz = SprachAntwort(status: "lokal", ton: Data())
        guard let stand = basis, stand.eingeschraenkt != true,
              !text.isEmpty, text.unicodeScalars.count <= 2000, !Task.isCancelled else { return ersatz }
        let start = anmeldung
        do {
            let eingabe = VorleseWunsch(sitzung: stand.sitzung, text: text)
            let antwort: SprachAntwort = try await frage(.basisVorlesen, eingabe)
            guard !Task.isCancelled, start == anmeldung, stand.sitzung == basis?.sitzung else { return ersatz }
            return antwort
        } catch { return ersatz }
    }

    func ordnen(text: String, bisher: String, vorgang: UUID? = nil, stoppen: Bool = false) async -> Gedankenantwort? {
        guard let stand = basis, stand.eingeschraenkt != true else { return nil }
        let start = anmeldung
        do {
            guard vorgang == nil || stand.fortsetzen == true, !stoppen || vorgang != nil else { return nil }
            let nummer = vorgang?.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let eingabe = SortierWunsch(sitzung: stand.sitzung, text: text, bisher: bisher,
                                        vorgang: nummer, modus: stoppen ? "stopp" : nil)
            let antwort: Gedankenantwort = try await frage(.basisSortieren, eingabe)
            guard !Task.isCancelled, start == anmeldung, stand.sitzung == basis?.sitzung else { return nil }
            return antwort
        } catch {
            return nil
        }
    }

    func anmelden() async {
        guard gekoppelt, !basisLaedt, basis == nil else { return }
        startAnmeldungOffen = false
        let start = anmeldung
        basisLaedt = true
        basisMeldung = ""
        defer { if start == anmeldung { basisLaedt = false } }
        do {
            let fragezeichen: BasisAnfang = try await frage(.basisAnfrage, Leer())
            guard start == anmeldung else { return }
            let neu: MeineBasis = try await frage(.basisStart, fragezeichen, mit: .freigabe,
                                                 anzeige: "Bei Nova anmelden")
            guard start == anmeldung, gekoppelt, neu.kosten == 0 else { return }
            basis = neu
            entwuerfeOeffnen()
            await auffrischen()
        } catch {
            if start == anmeldung {
                switch error {
                case NovaFehler.abgelehnt(.geraetGesperrt), NovaFehler.abgelehnt(.unbekanntesGeraet):
                    basisMeldung = "Dieses Gerät hat keinen Zugang mehr."
                case NovaFehler.nichtErreichbar:
                    basisMeldung = "Der Nova-Server ist gerade nicht erreichbar."
                case NovaFehler.abgelehnt(.formFalsch):
                    basisMeldung = "Der Nova-Server braucht die passende Version."
                default:
                    basisMeldung = "Anmeldung nicht bestätigt. Bitte versuche es erneut."
                }
            }
        }
    }

    func sperren(_ hinweis: String = "", beimNaechstenOeffnen: Bool = false) {
        startAnmeldungOffen = beimNaechstenOeffnen
        let alt = basis?.sitzung
        direkterStart = nil
        gedankenArbeit?.cancel()
        gedankenArbeit = nil
        entwuerfeSichern()
        anmeldung += 1
        laeuftAb = false
        basis = nil
        basisLaedt = false
        basisMeldung = hinweis
        unterwegs = nil
        hausHinweis = nil
        messungen = []
        raeume = nil
        kalenderBis = .distantPast
        gespraech.leeren()
        auftragskarte = nil
        vorschlag = nil
        raeume = nil
        projekte = nil
        gesamtstand = nil
        kartenSchliessen()
        meldung = nil
        if let alt {
            Task {
                let _: Leer? = try? await frage(.basisEnde, BasisSitzung(sitzung: alt))
            }
        }
    }

    func pruefeLaufzeit() async {
        guard basis != nil else { return }
        let beginn = anmeldung
        do {
            try await Task.sleep(nanoseconds: 830_000_000_000)
            guard anmeldung == beginn else { return }
            laeuftAb = true
            try await Task.sleep(nanoseconds: 60_000_000_000)
        } catch { return }
        if anmeldung == beginn { sperren("Deine Sitzung ist abgelaufen.") }
    }

    @discardableResult
    func basisLaden(_ plan: BasisPlan? = nil, mitKosten: Bool = false) async -> Bool {
        guard let alt = basis, !basisLaedt else { return false }
        let start = anmeldung
        basisLaedt = true
        basisMeldung = ""
        defer { if start == anmeldung { basisLaedt = false } }
        do {
            let neu: MeineBasis
            if let plan {
                guard plan.wunsch.beleg == alt.beleg, plan.wunsch.sitzung == alt.sitzung else {
                    basisMeldung = "Der Stand hat sich geändert. Bitte erneut auswählen."
                    return false
                }
                neu = try await frage(.basisAendern, plan.wunsch, mit: .freigabe,
                                      anzeige: "Die angezeigte Änderung in Nova bestätigen")
            } else {
                let wunsch = BasisSitzung(sitzung: alt.sitzung,
                                            ueberblick: mitKosten && alt.fortsetzen == true ? "kosten" : nil)
                neu = try await frage(.basisLesen, wunsch)
            }
            guard start == anmeldung, gekoppelt, neu.sitzung == alt.sitzung, neu.kosten == 0 else { return false }
            basis = neu
            basisMeldung = neu.hinweis
            return true
        } catch {
            guard start == anmeldung else { return false }
            switch error {
            case NovaFehler.abgelehnt(.abgelaufen):
                // Ein abgelaufener Beleg darf nur neu gelesen, nie still wiederholt werden.
                if plan != nil {
                    do {
                        let frisch: MeineBasis = try await frage(.basisLesen, BasisSitzung(sitzung: alt.sitzung))
                        guard start == anmeldung, frisch.sitzung == alt.sitzung, frisch.kosten == 0 else { return false }
                        basis = frisch
                        basisMeldung = "Der Stand war veraltet. Bitte prüfe ihn und wähle erneut."
                        return false
                    } catch {
                        guard start == anmeldung else { return false }
                    }
                }
                sperren("Bitte melde dich erneut an.")
            case NovaFehler.abgelehnt(.geraetGesperrt), NovaFehler.abgelehnt(.unbekanntesGeraet):
                sperren("Dieses Gerät hat keinen Zugang mehr.")
            case NovaFehler.abgelehnt(.nichtErlaubt):
                basisMeldung = "Nichts übernommen. Prüfe doppelte Titel oder lange Zahlen und aktualisiere die Karte."
            case is SchluesselFehler:
                basisMeldung = "Nicht bestätigt. Du kannst es erneut versuchen."
            default:
                basisMeldung = "Keine Bestätigung erhalten. Bitte aktualisieren und den Stand prüfen."
            }
            return false
        }
    }

    // MARK: Senden

    private var nummerBesetzt = false

    /// Sendet eine Nachricht und liest die Antwort. Laufen zwei Nachrichten fast gleichzeitig, kann die spätere die
    /// frühere überholen; der Dienst lehnt die frühere dann als „zu alt“ ab und tut nichts. Nur in diesem Fall wird
    /// sie einmal mit neuer Nummer wiederholt. Bei jedem anderen Fehler wird nie von selbst wiederholt: Sonst könnte
    /// etwas doppelt geschaltet werden.
    private func frage<Inhalt: Codable, Daten: Decodable>(_ art: NachrichtArt, _ inhalt: Inhalt, mit schluessel: SchluesselArt = .geraet,
                                                          anzeige: String = "") async throws -> Daten {
        do {
            return try await einmal(art, inhalt, mit: schluessel, anzeige: anzeige)
        } catch NovaFehler.abgelehnt(.zaehlerAlt) where schluessel == .geraet {
            // Wiederholen nur bei Lesezugriffen, Ersetzungen oder einmalig verbrauchbaren Antworten.
            switch art {
            case .verlaufHolen, .fragenHolen, .frageAntwort, .basisLesen, .hausHolen, .projekteHolen,
                 .kontenHolen, .tagesblickSenden: break
            default: throw NovaFehler.abgelehnt(.zaehlerAlt)
            }
            return try await einmal(art, inhalt, mit: schluessel, anzeige: anzeige)
        }
    }

    private func einmal<Inhalt: Codable, Daten: Decodable>(_ art: NachrichtArt, _ inhalt: Inhalt, mit schluessel: SchluesselArt,
                                                           anzeige: String) async throws -> Daten {
        // Nummer ziehen und unterschreiben geschehen unter einer Sperre. Sonst zieht eine andere Nachricht eine höhere
        // Nummer und kommt zuerst an, während die Face-ID-Abfrage noch läuft; der Dienst lehnt die ältere Nummer ab (037).
        let anfang = anmeldung
        while nummerBesetzt { try await Task.sleep(nanoseconds: 40_000_000) }
        guard anfang == anmeldung else { throw CancellationError() }
        nummerBesetzt = true
        var freigegeben = false
        func freigeben() { if !freigegeben { freigegeben = true; nummerBesetzt = false } }
        defer { freigeben() }
        guard var gemerkt = kopplung else { throw NovaFehler.nichtGekoppelt }
        gemerkt.laufnummer = Laufnummer.naechste(letzte: gemerkt.laufnummer, jetzt: Date())
        kopplung = gemerkt
        #if APP_TESTS && targetEnvironment(simulator)
        if gemerkt.bestaetigt && !simulation { Merker.schreiben(gemerkt) }
        #else
        if gemerkt.bestaetigt { Merker.schreiben(gemerkt) }
        #endif

        let koerper = Koerper(v: Vertrag.version, art: art, geraet: gemerkt.geraet, zaehler: gemerkt.laufnummer,
                              schluessel: schluessel, inhalt: inhalt)
        let text = String(decoding: try JSONEncoder().encode(koerper), as: UTF8.self)
        func signieren() async throws -> String {
            try await Task.detached {
                try Schluesselbund.unterschreiben(text, mit: schluessel, anzeige: anzeige)
            }.value
        }
        #if APP_TESTS && targetEnvironment(simulator)
        let unterschrift = simulation ? "" : try await signieren()
        #else
        let unterschrift = try await signieren()
        #endif
        freigeben()
        guard anfang == anmeldung else { throw CancellationError() }

        let roh: Data
        do {
            roh = try await verbindung.sende(Nachricht(koerper: text, unterschrift: unterschrift), an: gemerkt.adresse,
                                             fingerabdruck: gemerkt.fingerabdruck)
        } catch {
            guard anfang == anmeldung else { throw CancellationError() }
            letzterNetzfehler = (error as NSError).code                  // nur die Nummer, nie Adresse oder Inhalt
            if gemerkt.bestaetigt, kopplung != nil { stand = .nichtErreichbar }
            throw NovaFehler.nichtErreichbar
        }
        guard anfang == anmeldung else { throw CancellationError() }
        let kopf = try JSONDecoder().decode(AntwortKopf.self, from: roh)
        guard kopf.ok else {
            if kopf.grund == .unbekanntesGeraet || kopf.grund == .geraetGesperrt {
                entwuerfeVerwerfen()
                stand = .abgelehnt(kopf.grund)
                if basis != nil { sperren("Dieses Gerät hat keinen Zugang mehr.") }
            }
            if kopf.grund == .abgelaufen && basis != nil && art != .basisAendern && art != .basisEnde {
                sperren("Deine Sitzung ist abgelaufen.")
            }
            throw NovaFehler.abgelehnt(kopf.grund)
        }
        if gemerkt.bestaetigt, kopplung != nil { stand = .verbunden }     // nicht, wenn inzwischen getrennt wurde
        return try JSONDecoder().decode(AntwortDaten<Daten>.self, from: roh).daten
    }

    private var letzterNetzfehler: Int?

    /// Macht aus einem Fehler den Satz für die Oberfläche.
    private func melden(_ fehler: Error) {
        if fehler is CancellationError { return }
        switch fehler {
        case NovaFehler.abgelehnt(let grund): meldung = grund.satz
        case NovaFehler.nichtErreichbar:
            meldung = VerbindungsStand.nichtErreichbar.satz + (letzterNetzfehler.map { " (Fehler \($0))" } ?? "")
        case NovaFehler.nichtGekoppelt: meldung = VerbindungsStand.nichtGekoppelt.satz
        case is SchluesselFehler: meldung = "Der Schlüssel im iPhone ließ sich nicht benutzen. Bitte neu koppeln."
        default: meldung = "Das hat nicht geklappt. Versuch es noch einmal."
        }
    }

    // MARK: Koppeln

    /// Nach dem Scannen oder Einfügen: zwei neue Schlüsselpaare im Chip anlegen und in zwei Schritten anmelden.
    /// Schritt 1: Code, öffentliche Schlüssel und die Zusage auf einen eigenen Zufallswert. Der Dienst antwortet mit
    /// seinem Zufallswert. Schritt 2: den eigenen Zufallswert zeigen. Die sechs Ziffern und das Fertig-Wort rechnet die
    /// App danach selbst, mit dem Fingerabdruck, den sie sich aus Bild oder Text gemerkt hat. Vom Dienst nimmt sie
    /// weder Ziffern noch Wort an. Verbunden ist sie danach noch nicht: Das entscheidet allein fertigwortPruefen.
    func koppeln(_ bild: Koppelbild) async {
        guard !gekoppelt, fachGeraet == nil else {
            meldung = "Bitte trenne zuerst die bisherige Verbindung."
            return
        }
        entwuerfeVerwerfen()
        meldung = nil
        versuch = nil
        do {
            let geraet = try Schluesselbund.anlegen(.geraet)
            let freigabe = try Schluesselbund.anlegen(.freigabe)
            let zufall = Koppelrechnung.zufall()
            kopplung = Kopplung(adresse: bild.adresse, fingerabdruck: bild.fingerabdruck, geraet: "", bestaetigt: false, laufnummer: 0)
            let zusage = Koppelrechnung.zusage(schluesselGeraet: geraet, schluesselFreigabe: freigabe, zufallApp: zufall)
            let inhalt = GeraetAnmelden(code: bild.code, geraet_art: .iphone, schluessel_geraet: geraet, schluessel_freigabe: freigabe,
                                        zusage: zusage)
            let angemeldet: Angemeldet = try await frage(.geraetAnmelden, inhalt)
            guard Koppelbild.istHex(angemeldet.zufall, laenge: 64), Koppelbild.istHex(angemeldet.geraet, laenge: 16) else {
                throw NovaFehler.abgelehnt(.formFalsch)
            }
            kopplung?.geraet = angemeldet.geraet
            let _: Leer = try await frage(.geraetOeffnen, GeraetOeffnen(zufall: zufall))
            let ziffern = Koppelrechnung.pruefzeichen(
                code: bild.code, fingerabdruck: bild.fingerabdruck, schluesselGeraet: geraet, schluesselFreigabe: freigabe,
                zufallApp: zufall, zufallDienst: angemeldet.zufall)
            let wort = Koppelrechnung.fertigwort(
                code: bild.code, fingerabdruck: bild.fingerabdruck, schluesselGeraet: geraet, schluesselFreigabe: freigabe,
                zufallApp: zufall, zufallDienst: angemeldet.zufall)
            versuch = Koppelversuch(ziffern: ziffern, wort: wort)
            stand = .wartetAufBestaetigung(ziffern)
        } catch {
            koppelnVerwerfen()
            melden(error)
        }
    }

    /// Du hast das Fertig-Wort vom Mini-PC eingetippt. Die App vergleicht es mit ihrem eigenen und fragt dazu niemanden.
    /// Nur hier wird aus dem Koppeln eine Verbindung. Antwort: Ist die App jetzt verbunden?
    func fertigwortPruefen(_ eingabe: String) async -> Bool {
        guard case .wartetAufBestaetigung = stand, var laufend = versuch, kopplung != nil else { return gekoppelt }
        let ergebnis = laufend.pruefen(eingabe)
        versuch = laufend
        switch ergebnis {
        case .stimmt:
            versuch = nil
            kopplung?.bestaetigt = true
            if let gemerkt = kopplung { Merker.schreiben(gemerkt) }
            stand = .verbunden
            meldung = nil
            return true
        case .nochmal:
            meldung = "Das Wort stimmt nicht. Tippe genau das Fertig-Wort ein, das der Mini-PC zeigt."
            return false
        case .verworfen:
            koppelnVerwerfen()
            meldung = "Das Fertig-Wort war zu oft falsch. Die App ist nicht verbunden. Stimmte dein Tippen, war am anderen Ende nicht dein Mini-PC: Sag Zero Bescheid."
            return false
        }
    }

    /// Bricht ein laufendes Koppeln ab. Nichts bleibt gemerkt.
    func koppelnAbbrechen() {
        guard !gekoppelt else { return }
        koppelnVerwerfen()
        meldung = nil
    }

    private func koppelnVerwerfen() {
        entwuerfeVerwerfen()
        versuch = nil
        kopplung = nil
        Merker.entfernen()
        stand = .nichtGekoppelt
    }

    /// Achtet beim Warten nur darauf, ob das Koppeln am Mini-PC verworfen wurde oder abgelaufen ist; dann geht die
    /// Seite zurück auf Anfang. Eine gute Antwort bewirkt hier nichts und ihr Inhalt wird weggeworfen: Verbunden ist
    /// die App erst mit dem Fertig-Wort.
    func aufVerwerfenAchten() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard case .wartetAufBestaetigung = stand, versuch != nil else { return }
            do {
                let _: Fragen = try await frage(.fragenHolen, Leer())
            } catch NovaFehler.abgelehnt(let grund) where Koppelversuch.vorbei(grund) {
                guard versuch != nil, !gekoppelt else { return }      // inzwischen verbunden oder abgebrochen
                koppelnVerwerfen()
                meldung = "Das Koppeln wurde am Mini-PC beendet oder ist abgelaufen. Starte es dort neu."
                return
            } catch {
                continue                                         // gerade nicht erreichbar oder noch nicht so weit
            }
        }
    }

    /// Trennt die App von Nova: Schlüssel und Kopplung verschwinden vom iPhone. Am Mini-PC bleibt das Gerät in der
    /// Liste, kann aber nichts mehr unterschreiben.
    func entkoppeln() {
        Privatwahl().speichern()
        UserDefaults.standard.set(false, forKey: abgleichMerker)
        entwuerfeVerwerfen()
        sperren()
        Schluesselbund.entfernen(.geraet)
        Schluesselbund.entfernen(.freigabe)
        Merker.entfernen()
        kopplung = nil
        versuch = nil
        gespraech.leeren()
        unterwegs = nil
        vorschlag = nil
        raeume = nil
        projekte = nil
        gesamtstand = nil
        kartenSchliessen()
        stand = .nichtGekoppelt
    }

    // MARK: Gespräch

    /// Lädt die neuesten Beiträge und die offenen Fragen. Läuft beim Öffnen der App.
    func auffrischen() async {
        guard gekoppelt, !frischtAuf else { return }
        let start = anmeldung
        frischtAuf = true
        defer { frischtAuf = false }
        do {
            let verlauf: Verlauf = try await frage(.verlaufHolen, VerlaufHolen(vor: 0, anzahl: Gespraech.seite))
            guard start == anmeldung else { return }
            gespraech.uebernehmen(verlauf)
            let liste: Fragen = try await frage(.fragenHolen, Leer())
            guard start == anmeldung else { return }
            // Der frühere Dienst stellt selbst eine Frage zur automatischen Haussteuerung.
            kartenZeigen(liste.fragen)
            meldung = nil
        } catch {
            melden(error)
        }
    }

    func aeltereLaden() async {
        guard gekoppelt, gespraech.mehrAeltere else { return }
        do {
            let verlauf: Verlauf = try await frage(.verlaufHolen, VerlaufHolen(vor: gespraech.aeltesteNummer, anzahl: Gespraech.seite))
            gespraech.uebernehmen(verlauf, aeltere: true)
        } catch {
            melden(error)
        }
    }

    private var kalenderBis = Date.distantPast

    /// Schickt einen Text an Nova und wartet auf die Antwort. Rückgabe bedeutet nur, dass das Senden begonnen hat.
    func senden(_ roh: String, gesprochen: Bool, nachAbbruch: Bool = false) -> Bool {
        let text = Gespraech.bereinigt(roh)
        guard gekoppelt, !nurSortieren, basis?.eingeschraenkt != true, unterwegs == nil,
              chatEntwurf == roh, !chatUngeklaert, (!nachAbbruchGeaendert || nachAbbruch), !text.isEmpty, Gespraech.passt(text) else { return false }
        let start = anmeldung
        let vorher = chatPruefung
        let vorgang = basis?.fortsetzen == true ? UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() : nil
        chatPruefung = ChatPruefung(text: text, nach: gespraech.beitraege.last?.nr ?? 0, vorgang: vorgang)
        if kopplung?.geraet.isEmpty == false && !entwuerfeSichern() {
            chatPruefung = vorher
            meldung = "Ich kann den Entwurf nicht sicher ablegen. Ich habe ihn nicht gesendet."
            return false
        }
        unterwegs = text
        vorschlag = nil
        auftragskarte = nil
        meldung = nil
        Task {
            do {
                // Auch eine Nachfrage kurz danach („und danach?“) bekommt die Termine mit.
                var mit = KalenderText.passtZu(text)
                if mit { kalenderBis = Date().addingTimeInterval(120) }
                if !mit && text.lowercased().hasPrefix("und ") { mit = Date() < kalenderBis }
                let daten = mit ? await KalenderText.holen() : nil
                guard start == anmeldung else { return }
                let antwort: ChatAntwort = try await frage(.chatSenden, ChatSenden(text: text, eingabe: gesprochen ? "sprache" : "text", daten: daten, vorgang: vorgang))
                guard start == anmeldung else { return }
                if let vorgang {
                    guard antwort.beitrag.vorgang == vorgang, antwort.antwort.vorgang == vorgang else {
                        throw URLError(.cannotParseResponse)
                    }
                }
                chatPruefung = nil
                if chatEntwurf == roh { chatEntwurf = "" }
                entwuerfeSichern()
                gespraech.aufnehmen([antwort.beitrag, antwort.antwort])
                vorschlag = antwort.vorschlag
                auftragskarte = antwort.auftrag
            } catch {
                guard start == anmeldung else { return }
                meldung = "Die Antwort fehlt. Tippe auf „Nach der Antwort sehen“. Ich sende nichts erneut."
            }
            if start == anmeldung { unterwegs = nil }
        }
        return true
    }

    /// Ja oder Nein zu Novas Vorschlag. Erst das unterschriebene Ja lässt den Dienst schalten.
    func vorschlagBeantworten(ja: Bool) async {
        guard gekoppelt, let offen = vorschlag else { return }
        if ja {
            vorschlag = nil
            meldung = "Nutze zum Schalten die geprüfte Haussteuerung."
            return
        }
        vorschlag = nil
        do {
            let inhalt = VorschlagAntwort(nummer: offen.nummer, pruefwert: offen.pruefwert, entscheidung: ja ? "ja" : "nein")
            let ergebnis: VorschlagErgebnis = try await frage(.vorschlagAntwort, inhalt)
            gespraech.aufnehmen([ergebnis.antwort])
        } catch {
            melden(error)
        }
    }

    /// Ja oder Nein zur Auftragskarte. Ein Ja unterschreibt der Freigabe-Schlüssel; dabei fragt das iPhone nach Face ID.
    func auftragBeantworten(ja: Bool) async {
        guard gekoppelt, let offen = auftragskarte else { return }
        do {
            let inhalt = AuftragAntwort(nummer: offen.nummer, pruefwert: offen.pruefwert, entscheidung: ja ? "ja" : "nein")
            let ergebnis: AuftragErgebnis = try await frage(.auftragAntwort, inhalt, mit: ja ? .freigabe : .geraet,
                                                            anzeige: "Auftrag an Zero: " + offen.was)
            guard auftragskarte == offen else { return }
            auftragskarte = nil
            gespraech.aufnehmen([ergebnis.antwort])
        } catch {
            melden(error)
        }
    }

    // MARK: Haus

    /// Sagt dem Dienst, wohin Mitteilungen gehen. Klappt es nicht, wird es beim nächsten Start wieder versucht.
    func pushAnmelden(_ kennung: String) async {
        guard gekoppelt, basis != nil else { return }
        let thema = Bundle.main.bundleIdentifier ?? ""
        let _: Leer? = try? await frage(.pushAnmelden, PushAnmelden(kennung: kennung, thema: thema))
    }

    /// Schickt die nächsten Termine und Erinnerungen für den Startbildschirm (033). Ein Fehlschlag bleibt still.
    @Published private(set) var abgleich = ""
    private var sendetTag = false
    private var erneutSenden = false
    private let abgleichMerker = "Nova.Tagesblick.aufServer"

    func tagesblickSenden(manuell: Bool = false) async {
        if !manuell && !AppAblauf.abgleich.an && Privatwahl.aktuell.anServer &&
            !UserDefaults.standard.bool(forKey: "Nova.LeerungOffen") { return }
        if sendetTag { erneutSenden = true; return }
        sendetTag = true
        defer { sendetTag = false }
        repeat {
            erneutSenden = false
            let start = anmeldung
            let wahl = Privatwahl.aktuell
            let merker = UserDefaults.standard
            guard gekoppelt, basis != nil else { return }
            if !wahl.anServer && !merker.bool(forKey: abgleichMerker) {
                abgleich = ""
                return
            }
            abgleich = "Ich gleiche ab …"
            let leeren = !wahl.anServer || (!manuell && !AppAblauf.abgleich.an)
            let daten = await KalenderText.tagesblick(leeren: leeren)
            guard start == anmeldung, basis != nil else { return }
            guard wahl == Privatwahl.aktuell else { erneutSenden = true; continue }
            guard let daten else { abgleich = "Abgleich wartet auf einen neuen Versuch."; return }
            if wahl.anServer { merker.set(true, forKey: abgleichMerker) }
            let ergebnis: TagesblickAblage? = try? await frage(.tagesblickSenden, TagesblickSenden(daten: daten))
            guard start == anmeldung else { return }
            if ergebnis?.gespeichert == true {
                merker.set(!leeren, forKey: abgleichMerker)
                if !erneutSenden && wahl == Privatwahl.aktuell {
                    merker.set(false, forKey: "Nova.LeerungOffen")
                }
                abgleich = !leeren
                    ? "Abgeglichen um " + Date.now.formatted(date: .omitted, time: .shortened)
                    : "Die Übersicht auf dem Server ist leer."
            } else {
                abgleich = "Abgleich ausstehend. Ich versuche es erneut."
            }
        } while erneutSenden && !Task.isCancelled
    }

    // MARK: Fernbedienung des Butler-Browsers (037)

    /// Beginnt eine Sitzung. Der Dienst verlangt dafür den Freigabe-Schlüssel; dabei fragt das iPhone nach Face ID.
    func browserStarten() async -> Bool {
        guard gekoppelt else { return false }
        do {
            let _: BrowserGestartet = try await frage(.browserStart, Leer(), mit: .freigabe, anzeige: "Den Browser zu Hause fernbedienen")
            meldung = nil
            return true
        } catch {
            melden(error)
            return false
        }
    }

    func browserBild() async -> BrowserBild? {
        guard gekoppelt else { return nil }
        return try? await frage(.browserBild, Leer())
    }

    /// Wählt die Seite für die Anmeldung. Der Dienst öffnet sie in einem neuen Tab und nennt den Rechnernamen, auf dem
    /// er später eintragen wird (nil, wenn es keine Seite zum Anmelden ist). Ein leerer Name meint die Seite, die gerade vorne steht.
    func browserAnmeldeStart(_ name: String) async -> String? {
        guard gekoppelt else { return nil }
        let inhalt = BrowserEingabe(was: "anmelden_start", x: 0, y: 0, text: name, taste: "")
        let ziel: BrowserZiel? = try? await frage(.browserEingabe, inhalt)
        return ziel?.host
    }

    /// Gibt die Zugangsdaten an den Dienst, der sie auf der gewählten Seite einträgt. Nichts wird gemerkt.
    func browserAnmelden(benutzer: String, kennwort: String) async -> BrowserAnmeldeErgebnis? {
        guard gekoppelt else { return nil }
        return try? await frage(.browserAnmelden, BrowserAnmelden(benutzer: benutzer, kennwort: kennwort))
    }

    /// Stand der Anmeldungen (GitHub, Apple). Braucht kein Face ID; „jetzt“ stößt eine neue Prüfung an.
    func kontenHolen(jetzt: Bool = false) async -> KontenStand? {
        guard gekoppelt else { return nil }
        return try? await frage(jetzt ? .kontenPruefen : .kontenHolen, Leer())
    }

    func browserTabs() async -> [BrowserTab]? {
        guard gekoppelt else { return nil }
        let antwort: BrowserTabs? = try? await frage(.browserTabs, Leer())
        return antwort?.tabs
    }

    func browserEingabe(_ was: String, x: Int = 0, y: Int = 0, text: String = "", taste: String = "") async -> Bool {
        guard gekoppelt else { return false }
        let inhalt = BrowserEingabe(was: was, x: x, y: y, text: text, taste: taste)
        let ergebnis: Leer? = try? await frage(.browserEingabe, inhalt)
        return ergebnis != nil
    }

    func browserBeenden() async {
        guard gekoppelt else { return }
        let _: Leer? = try? await frage(.browserEnde, Leer())
    }

    func projekteLaden() async {
        guard gekoppelt else { return }
        do {
            let stand: Projekte = try await frage(.projekteHolen, Leer())
            projekte = stand.projekte
            gesamtstand = stand.stand
            meldung = nil
        } catch {
            melden(error)
        }
    }

    /// „leise“: das Nachziehen im Hintergrund. Es meldet keine Fehler und überschreibt keinen frischen Tipp.
    func hausLaden(leise: Bool = false) async {
        guard gekoppelt, basis?.hausFest == true, !(leise && schaltetGerade > 0) else { return }
        let start = anmeldung
        let vorher = schaltungen
        do {
            let haus: HausStand = try await frage(.hausHolen, Leer())
            guard start == anmeldung, basis?.hausFest == true, vorher == schaltungen else { return }           // inzwischen wurde getippt: der Stand ist veraltet
            messungen = (haus.messwerte ?? []).filter { ["wetter", "temperatur"].contains($0.art) }
            raeume = haus.raeume.compactMap { raum in
                let erlaubt = raum.geraete.filter { $0.art == .licht || $0.art == .szene }
                return erlaubt.isEmpty ? nil : Raum(name: raum.name, geraete: erlaubt)
            }
            hausHinweis = HausRegeln.hinweis(haus.hinweis)
            meldung = nil
        } catch {
            if !leise { melden(error) }
        }
    }

    private var schaltungen = 0
    private var schaltetGerade = 0

    /// Ein Tipp auf eine Kachel: Die Kachel springt sofort um, der Wunsch geht an den Dienst, sein Stand gilt danach.
    /// Klappt es nicht, springt die Kachel zurück.
    func schalten(_ kachel: Kachel, _ wunsch: Schaltwunsch) async {
        guard gekoppelt, basis?.hausFest == true, hausHinweis == nil,
              raeume?.contains(where: { $0.geraete.contains(kachel) }) == true,
              HausRegeln.freigegeben(kachel, wunsch, zur: Date()) else {
            meldung = "Diese Schaltung ist gesperrt. Nachts bleibt alles ruhig."
            return
        }
        let start = anmeldung
        schaltungen += 1
        schaltetGerade += 1
        defer { schaltetGerade -= 1 }
        if let alle = raeume {
            raeume = HausRegeln.ersetzt(alle, durch: HausRegeln.erwartet(kachel, wunsch))
        }
        do {
            let inhalt = HausSchalten(kennung: kachel.kennung, aktion: wunsch.aktion, wert: wunsch.wert)
            let ergebnis: Geschaltet = try await frage(.hausSchalten, inhalt, mit: .freigabe,
                                                         anzeige: "Lichtänderung bestätigen")
            guard start == anmeldung, ergebnis.geraet.art == kachel.art,
                  ergebnis.geraet.kennung == kachel.kennung else { return }
            if let alle = raeume {
                raeume = HausRegeln.ersetzt(alle, durch: ergebnis.geraet)
            }
            meldung = nil
        } catch {
            if let alle = raeume {
                raeume = HausRegeln.ersetzt(alle, durch: kachel)
            }
            melden(error)
        }
    }

    // MARK: Fragen

    /// Ja oder Nein zu einer Frage. Ein Ja der Stufe „Face ID“ unterschreibt der Freigabe-Schlüssel; dabei fragt das
    /// iPhone selbst nach Face ID und zeigt den Text der Frage.
    func beantworten(_ frage: Frage, ja: Bool) async {
        guard !frage.kennung.hasPrefix("nova-"), gekoppelt else { return }
        kartenLaden()
        guard kartenstatus.offen(frage), antwortet.insert(frage.kennung).inserted else { return }
        let start = anmeldung
        defer { if start == anmeldung { antwortet.remove(frage.kennung) } }
        do {
            let inhalt = FrageAntwort(kennung: frage.kennung, pruefwert: frage.pruefwert, entscheidung: ja ? "ja" : "nein")
            let mitFaceId = ja && frage.stufe == .faceId
            let _: Entschieden = try await self.frage(.frageAntwort, inhalt, mit: mitFaceId ? .freigabe : .geraet, anzeige: frage.text)
            guard start == anmeldung else { return }
            erledigt(frage)
            meldung = nil
        } catch NovaFehler.abgelehnt(.schonBeantwortet) {
            guard start == anmeldung else { return }
            erledigt(frage)
            meldung = nil
        } catch NovaFehler.abgelehnt(.frageUnbekannt) {
            guard start == anmeldung else { return }
            fragen.removeAll { $0.kennung == frage.kennung }
            meldung = "Diese Karte ist nicht mehr offen."
        } catch {
            guard start == anmeldung else { return }
            melden(error)
        }
    }
}
