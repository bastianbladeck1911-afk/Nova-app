// Die Verbindung der App zu Nova (Auftrag 025): verpackt, unterschreibt, sendet und zeigt die Antwort.
// Diese Klasse entscheidet nichts. Was Nova darf und was geschaltet wird, prüft allein der Dienst auf dem Mini-PC.
// Gemerkt wird nur die Kopplung (Dienste/Schluessel.swift, „Merker“). Gespräch, Haus und Fragen leben nur im
// Arbeitsspeicher und kommen beim Öffnen frisch vom Mini-PC. Nichts wird protokolliert.
// Wann die App als verbunden gilt (Fund F1 der Sicherheit): nur, nachdem du das Fertig-Wort vom Mini-PC richtig
// eingetippt hast. Die App vergleicht es mit dem Wort, das sie selbst gerechnet hat. Was ein Server antwortet, zählt
// dafür nicht: Auch ein fremder Rechner könnte „in Ordnung“ sagen.
import SwiftUI
import CryptoKit
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// Die Zielliste gilt nur für einen einzelnen Raumtipp, auch in derselben Sitzung.
private final class RaumFreigabe {
    private let wunsch: Schaltwunsch
    private var offen: [String: Kachel]

    init(_ plan: RaumSchaltung) {
        wunsch = plan.wunsch
        offen = Dictionary(uniqueKeysWithValues: plan.ziele.map { ($0.kennung, $0) })
    }

    func entnehmen(_ anfrage: HausSchalten) -> Kachel? {
        guard anfrage.aktion == wunsch.aktion, anfrage.wert == 0 else { return nil }
        return offen.removeValue(forKey: anfrage.kennung)
    }

    func beenden() {
        offen.removeAll()
    }
}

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
    @Published var einwurf = ""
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
    var schrift: Schreibstand {
        Schreibstand(chat: chatEntwurf, gedanken: gedankenText, karte: gedankenKarte,
                     pruefung: chatPruefung, einwurf: einwurf.isEmpty ? nil : einwurf)
    }

    private func entwuerfeOeffnen() {
        guard let geraet = kopplung?.geraet, !geraet.isEmpty, fachGeraet == nil else { return }
        do {
            if let alt = try Entwurfsfach.lesen(geraet), schrift.leer && !alt.leer {
                chatPruefung = alt.pruefung
                chatEntwurf = alt.chat
                einwurf = alt.einwurf ?? ""
                gedankenText = alt.gedanken
                gedankenKarte = alt.karte
                if !alt.chat.isEmpty || !alt.gedanken.isEmpty || alt.pruefung != nil {
                    schreibHinweis = "Entwurf zurückgeholt. Prüfe vor dem Senden, ob schon eine Antwort da ist."
                }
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
        einwurf = ""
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
    @Published private(set) var auftragsliste = Auftragsliste()
    var auftragskarte: AuftragKarte? { auftragsliste.sichtbar.first }
    private var kartenFolge = 0
    @Published private(set) var raeume: [Raum]?
    @Published private(set) var hausHinweis: String?
    @Published private(set) var hausAnmeldefehler: String?
    @Published private(set) var messungen: [HausMessung] = []
    @Published private(set) var fragen: [Frage] = []
    @Published private(set) var weggelegt: [Frage] = []
    private var kartenstatus = Kartenstatus()
    @Published private(set) var offeneAntworten = Set<String>()
    private var kartenKonto: String?
    private var antwortet = Set<String>()

    // MARK: Umstellung

    /// Der eine dauerhafte Hinweis auf verfallene frühere Auftragskarten. Liegt je Kopplung auf diesem iPhone.
    @Published private(set) var umstellung = Umstellungshinweis()
    private var umstellungOrt: URL?
    /// Ein gültiger Stand ließ sich zuletzt nicht speichern und wird beim nächsten Abruf nachgeholt.
    /// Gilt nie für einen beschädigten Stand: Der wird nicht überschrieben.
    private var umstellungNeuSchreiben = false

    /// Was die Oberfläche vom Umstellungshinweis zeigen darf. Nur hinter einer Authentifizierung auf diesem iPhone
    /// (angemeldet oder lokal mit Face ID geöffnet) und nur im Vordergrund. Gesperrt, vor der Anmeldung und im
    /// Hintergrund: nichts. Liest nur, sendet nichts.
    func umstellungOffen(vordergrund: Bool) -> Umstellungshinweis? {
        guard vordergrund, gekoppelt, basis != nil || nurAufgaben, umstellung.anzeige != .keine else { return nil }
        return umstellung
    }

    /// Welche der drei Flächen die Wurzel zeigt. Die Wurzel der Oberfläche entscheidet allein hiernach.
    enum Wurzelweg: Equatable { case lokaleAufgaben, anmelden, gespraech }
    var wurzelweg: Wurzelweg {
        if nurAufgaben { return .lokaleAufgaben }
        return gekoppelt && basis == nil ? .anmelden : .gespraech
    }

    /// Name der Hinweisdatei einer bestätigten Kopplung. Leer: Es gibt keine.
    private func umstellungName(_ k: Kopplung?) -> String {
        guard let k, k.bestaetigt else { return "" }
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        if k.geraet.isEmpty { return k.fingerabdruck }
        #endif
        return k.geraet
    }

    /// Eben gekoppelt: Die Kopplung beginnt mit einem eigenen, leeren Stand und merkt sich, seit wann es sie gibt.
    /// Was unter demselben Namen noch lag, gehört nicht zu ihr und wird ersetzt. Sendet nichts.
    private func umstellungNeuGekoppelt() {
        guard let ort = try? Umstellungshinweis.leseort(umstellungName(kopplung)) else { return umstellungLaden() }
        let neu = Umstellungshinweis(gekoppelt: Int(raumUhr().timeIntervalSince1970))
        umstellungOrt = ort
        umstellung = neu
        umstellungNeuSchreiben = (try? neu.sichern(ort)) == nil
    }

    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    /// Nur im fiktiven Simulatorlauf: derselbe Schritt wie nach dem richtigen Fertig-Wort.
    func testNeuGekoppelt() { precondition(simulation); umstellungNeuGekoppelt() }
    #endif

    private func umstellungLaden() {
        let name = umstellungName(kopplung)
        guard !name.isEmpty else {
            umstellungOrt = nil
            umstellungNeuSchreiben = false
            if umstellung != Umstellungshinweis() { umstellung = Umstellungshinweis() }
            return
        }
        guard let ort = try? Umstellungshinweis.leseort(name) else {
            // Eine bestätigte Kopplung mit ungeklärter Ablage darf nie „nichts gewesen“ anzeigen.
            umstellungOrt = nil
            umstellungNeuSchreiben = false
            umstellung = .unlesbar
            return
        }
        guard ort != umstellungOrt else { return }
        umstellungOrt = ort
        umstellung = Umstellungshinweis.lesen(ort)
        umstellungNeuSchreiben = false
    }

    /// Nimmt den Vermerk aus einer frischen Antwort des Dienstes auf. Sendet nichts.
    private func umstellungAufnehmen(_ liste: Fragen, vollstaendig: Bool) {
        umstellungLaden()
        guard let ort = umstellungOrt else { return }
        var neu = umstellung
        neu.uebernehmen(liste.umstellung)
        if neu != umstellung || umstellungNeuSchreiben {
            umstellung = neu
            // Beschädigt und weiter ohne gültigen Vermerk: Die Datei bleibt unangetastet, es gibt nichts nachzuholen.
            umstellungNeuSchreiben = neu.beschaedigt ? false : (try? neu.sichern(ort)) == nil
        }
        // Maßgeblich ist die gemerkte, geprüfte Umstellung, auch wenn der Hinweis längst bestätigt ist.
        guard let zeit = umstellung.zeit else { return }
        var steht = false
        if case .verfallen = umstellung.anzeige { steht = true }
        if vollstaendig { auftragsliste.verfallen(vor: zeit, bestaetigt: liste, hinweisSteht: steht) }
        auftragsliste.sperren(vor: zeit)
    }

    static let umstellungNichtGespeichert = "Das ließ sich nicht speichern. Der Hinweis bleibt stehen."

    /// „Verstanden“: einmal, bewusst, nur auf diesem iPhone. Es geht keine Nachricht an den Nova-Server.
    /// Bestätigen lässt sich nur, was gerade zu sehen sein darf: nie vor der Authentifizierung auf diesem iPhone.
    func umstellungVerstanden(_ kennung: String) {
        guard umstellungOffen(vordergrund: true) != nil, let ort = umstellungOrt else { return }
        var neu = umstellung
        guard neu.verstehen(kennung) else { return }
        do {
            try neu.sichern(ort)
            umstellung = neu
        } catch {
            meldung = Self.umstellungNichtGespeichert
        }
    }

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
        auftragsliste.zurueckholen()
        kartenstatus.zurueckholen()
        kartenstatus.sichern(kartenKonto)
        kartenZeigen(fragen + weggelegt)
    }

    func vorschlagAusblenden(_ alt: Vorschlag) {
        if vorschlag == alt { vorschlag = nil }
    }

    func auftragAusblenden(_ alt: AuftragKarte) {
        auftragsliste.ausblenden(alt)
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
        offeneAntworten = []
        kartenstatus = Kartenstatus()
        kartenKonto = nil
    }
    @Published private(set) var projekte: [Projekt]?
    @Published private(set) var gesamtstand: StandGesamt?
    /// Ein Satz, wenn zuletzt etwas nicht geklappt hat. Die Oberfläche zeigt ihn und räumt ihn weg.
    @Published var meldung: String? {
        // Ein späterer Lichtabgleich darf niemals eine andere Meldung entfernen.
        didSet { lichtabgleich = nil }
    }
    private var lichtabgleich: Lichtabgleich?

    private let verbindung: Verbindung
    private let raumUhr: () -> Date
    private let hausAnmeldung = HausAnmeldung()
    private var kopplung: Kopplung?
    /// Das laufende Koppeln mit dem selbst gerechneten Fertig-Wort. Nur im Arbeitsspeicher, nie angezeigt, nie gesendet.
    private var versuch: Koppelversuch?
    private var frischtAuf = false
    @Published private var zuletztVollstaendig: TimeInterval?
    var kartenstandFehlt: Bool { zuletztVollstaendig == nil }

    init(verbindung: Verbindung = NetzVerbindung()) {
        self.verbindung = verbindung
        raumUhr = Date.init
        if let gemerkt = Merker.lesen(), gemerkt.bestaetigt, gemerkt.erlaubt {
            kopplung = gemerkt
            bereinigungPruefen()
            umstellungLaden()
            stand = .verbunden
        } else {
            // Eine nicht unterstützte, bestätigte Verbindung niemals still löschen.
            // Sie ruht sichtbar, bis du sie selbst trennst. Sonst gäbe es keinen Weg zurück zum Koppeln.
            if Merker.lesen()?.bestaetigt == true { ruhend = true } else { Merker.entfernen() }
        }
    }

    #if APP_TESTS && targetEnvironment(simulator)
    // Nur im Simulator-Testlauf. Die In-Memory-Leitung besitzt keinen echten Endpunkt.
    private var simulation = false
    #if HEIMWLAN_PROBE
    func testWLAN(_ bild: Koppelbild) {
        precondition(simulation && bild.heimWLAN && kopplung?.bestaetigt == true)
        let testkennung = kopplung?.fingerabdruck ?? ""
        kopplung?.geraet = testkennung
        kopplung?.heimWLAN = true
        kopplung?.adresse = bild.adresse
        kopplung?.fingerabdruck = bild.fingerabdruck
        precondition(kopplung?.erlaubt == true)
    }
    #endif
    init(simuliertMit leitung: Verbindung, verbunden: Bool = true, testbindung: String = UUID().uuidString,
         raumUhr: @escaping () -> Date = Date.init) {
        verbindung = leitung
        self.raumUhr = raumUhr
        simulation = true
        if verbunden {
            kopplung = Kopplung(adresse: "", fingerabdruck: testbindung, geraet: "", bestaetigt: true, laufnummer: 0)
            bereinigungPruefen()
            umstellungLaden()
            stand = .verbunden
        }
    }
    #endif

    var gekoppelt: Bool { kopplung?.bestaetigt == true }

    /// Eine bestätigte Verbindung ist gespeichert, die diese App-Version nicht nutzen kann.
    @Published private(set) var ruhend = false

    // MARK: Persönlicher Bereich. Ein Wechsel in den Hintergrund beendet die Sitzung.
    @Published private(set) var basis: MeineBasis?
    @Published private(set) var basisLaedt = false
    private var aufgabenFolge = 0
    @Published private var aufgabenGelesen = false

    // Ein alter Listenstand darf weder eine leere Liste bestätigen noch
    // eine offene Frage einer inzwischen erledigten Aufgabe zurückbringen.
    var aufgabenstand: MeineBasis? {
        guard aufgabenGelesen, !basisLaedt, unterwegs == nil, stand == .verbunden,
              buch?.offen != true, basis?.aufgabenVersion != 1 || buch != nil else { return nil }
        return basis
    }

    private func aufgabenVeraltet() {
        aufgabenFolge += 1
        aufgabenGelesen = false
    }

    @Published private(set) var basisMeldung = ""
    @Published private(set) var laeuftAb = false
    @Published private(set) var buch: Aufgabenbuch?
    @Published private(set) var lokaleAntwort = ""
    @Published private(set) var nurAufgaben = false
    private var ort: URL? {
        guard let k = kopplung else { return nil }
        return ablage(k)
    }
    private func ablage(_ k: Kopplung) -> URL? {
        guard k.bestaetigt else { return nil }
        #if APP_TESTS && targetEnvironment(simulator)
        if k.geraet.isEmpty { return try? Aufgabenbuch.datei(k.fingerabdruck) }
        #endif
        return try? Aufgabenbuch.datei(k.geraet)
    }

    /// Änderungen, die bisher nur auf diesem iPhone liegen. Gelesen wird allein die Anzahl, kein Inhalt,
    /// deshalb auch ohne Anmeldung. nil: Die Ablage ist da, aber nicht lesbar. Das zählt nie als „nichts offen“.
    var ausstehendLokal: Int? {
        if let b = buch { return b.ausgang.count }
        guard let k = kopplung ?? (ruhend ? Merker.lesen() : nil), let ort = ablage(k),
              FileManager.default.fileExists(atPath: ort.path) else { return 0 }
        return (try? Aufgabenbuch.lesen(ort))?.ausgang.count
    }

    /// Der ehrliche Satz vor dem Trennen. nil: Es steht nichts aus.
    var trennWarnung: String? {
        guard let zahl = ausstehendLokal else {
            return "Der Aufgabenstand auf diesem iPhone lässt sich gerade nicht lesen. Wenn du jetzt trennst, können Änderungen verloren gehen, die noch nicht beim Nova-Server sind."
        }
        if zahl == 0 { return nil }
        return (zahl == 1 ? "Eine Änderung liegt" : "\(zahl) Änderungen liegen") +
            " bisher nur auf diesem iPhone. Wenn du jetzt trennst, " + (zahl == 1 ? "kommt sie" : "kommen sie") +
            " nicht mehr beim Nova-Server an."
    }
    private func einlesen(_ neu: MeineBasis) -> Bool {
        guard neu.eingeschraenkt != true else {
            buch = nil
            return false
        }
        // Der alte Dienst ohne Aufgabenbuch bleibt lesbar. Ein fehlender Versionswert
        // darf aber keine schon vorhandene, versionierte Ablage umgehen.
        if (neu.aufgabenVersion ?? 0) == 0, neu.folgeAufgaben == nil, buch == nil,
           ort.map({ !FileManager.default.fileExists(atPath: $0.path) }) == true {
            return true
        }
        do {
            guard neu.aufgabenVersion == 1, let ort else { throw Aufgabenbuch.Fehler.ablage }
            var b: Aufgabenbuch
            do {
                b = try Aufgabenbuch.lesen(ort)
            } catch let fehler as CocoaError where fehler.code == .fileReadNoSuchFile && buch == nil {
                b = Aufgabenbuch()
            }
            try b.laden(neu)
            try b.speichern(ort)
            buch = b
            return true
        } catch {
            buch = nil
            lokaleAntwort = "Aufgabenstand unklar. Bitte aktualisieren."
            return false
        }
    }
    func lokalOeffnen() async {
        guard basis == nil, !basisLaedt, !nurAufgaben, case .nichtErreichbar = stand, let ort else { return }
        let start = anmeldung
        // Nur dieser kurzlebige Simulator-Bau: feste synthetische Entscheidung über die
        // vorhandene In-Memory-Leitung. Kein echtes Gerät/Schlüssel/biometrischer Nachweis.
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard simulation, let testPruefen, await testPruefen("Gesicht") else { return }
        #elseif canImport(LocalAuthentication)
        let kontext = LAContext()
        kontext.localizedFallbackTitle = ""
        guard kontext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
              kontext.biometryType == .faceID,
              (try? await kontext.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Nur lokale Nova-Aufgaben öffnen")) == true else { return }
        #elseif APP_TESTS && os(Linux)
        guard simulation, let testPruefen, await testPruefen("Gesicht") else { return }
        #else
        return
        #endif
        guard start == anmeldung, basis == nil, !basisLaedt, case .nichtErreichbar = stand else { return }
        guard let alt = try? Aufgabenbuch.lesen(ort) else {
            basisMeldung = "Keine geprüfte lokale Aufgabenliste verfügbar."
            return
        }
        buch = alt
        nurAufgaben = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000_000)
            if let self, self.anmeldung == start && self.nurAufgaben { self.sperren() }
        }
    }
    @discardableResult
    func lokalAbhaken(_ sichtbar: Eigenstand) -> Bool {
        guard nurAufgaben || (stand == .verbunden && basis?.aufgabenVersion == 1 &&
            basis?.eingeschraenkt != true && aufgabenGelesen && !basisLaedt && unterwegs == nil),
            let ort, var b = buch, b.abhaken(sichtbar) else { return false }
        do {
            try b.speichern(ort)
        } catch {
            buch = nil
            lokaleAntwort = "Speicherung nicht bestätigt. Bitte Stand erneut prüfen."
            return false
        }
        buch = b
        lokaleAntwort = sichtbar.titel + " lokal erledigt."
        if !nurAufgaben { Task { [weak self] in await self?.abgleichen() } }
        return true
    }

    private func eigen(_ text: String) -> Bool? {
        guard nurAufgaben || basis?.aufgabenVersion == 1 else { return nil }
        guard var b = buch, let ort else { lokaleAntwort = "Lokale Ablage nicht verfügbar."; return false }
        guard let antwort = b.bearbeiten(text, jetzt: raumUhr()) else {
            if nurAufgaben { lokaleAntwort = "Offline kann ich nur eigene Aufgaben bearbeiten."; return false }
            return nil
        }
        do {
            try b.speichern(ort)
            buch = b
            if antwort == Aufgabenbuch.verworfen {
                // Keine Antwort auf die Rückfrage: nichts ausführen, nichts senden, den Text nicht verlieren.
                // Erst ein zweites, bewusstes Senden geht den normalen Weg.
                lokaleAntwort = antwort + " Dein Text steht noch im Eingabefeld." +
                    (nurAufgaben ? "" : " Sende ihn noch einmal, wenn er als normale Nachricht gemeint ist.")
                return false
            }
            lokaleAntwort = antwort
            chatEntwurf = ""
            if !nurAufgaben {
                entwuerfeSichern()
                if b.ausgang.contains(where: { $0.phase == "lokal" }) {
                    Task { [weak self] in await self?.abgleichen() }
                }
            }
            return true
        } catch {
            lokaleAntwort = "Speicherung nicht bestätigt. Bitte Stand erneut prüfen."
            buch = nil
            return false
        }
    }

    func konflikt(_ a: Aenderung, fassung: String, lokal: Bool) {
        guard !gleichtAb, !basisLaedt, stand == .verbunden, let s = basis, s.aufgabenVersion == 1,
              var b = buch, let ort, let i = b.ausgang.firstIndex(of:a), a.phase == "konflikt",
              let aktuell = s.aufgaben.first(where: { $0.platz == a.ziel.platz }),
              aktuell.fassung == fassung else { return }
        if lokal {
            guard ["offen","wartet"].contains(aktuell.status) else { return }
            var ziel = a.ziel
            ziel.version = fassung
            b.ausgang[i] = Aenderung(ziel:ziel)
        }
        do {
            try b.laden(s, abschliessen: lokal ? nil : a.nummer)
            try b.speichern(ort)
            buch = b
            lokaleAntwort = lokal ? "Lokale Fassung vorgemerkt." : "Serverfassung übernommen."
        } catch { lokaleAntwort = "Auswahl nicht bestätigt." }
    }

    private var gleichtAb = false
    private struct Post: Codable {
        let version: Int
        let sitzung, nummer, modus, paket: String
    }
    private struct Beleg: Decodable { let nummer, status: String }

    // Nur ein ausdrücklich fehlender Beleg erlaubt das Angebot. Derselbe
    // Datensatz behält beim manuellen Wiederholen seine ursprüngliche Nummer.
    @Published private(set) var ohneBeleg = Set<String>()

    func abgleichen(wiederholen: Aenderung? = nil) async {
        guard !gleichtAb, !basisLaedt, let s = basis, s.aufgabenVersion == 1, let ort,
              s.eingeschraenkt != true, stand == .verbunden, let anfang = buch, anfang.offen else { return }
        if let w = wiederholen {
            guard w.phase == "versucht", anfang.ausgang.contains(w),
                  ohneBeleg.contains(w.nummer) else { return }
        }
        let start = anmeldung
        gleichtAb = true
        defer {
            if start == anmeldung {
                gleichtAb = false
                if buch?.ausgang.contains(where: { neu in
                    neu.phase == "lokal" && !anfang.ausgang.contains(where: { $0.nummer == neu.nummer })
                }) == true {
                    Task { [weak self] in await self?.abgleichen() }
                }
            }
        }
        for a in anfang.ausgang where a.phase != "konflikt" && (wiederholen == nil || wiederholen == a) {
            guard start == anmeldung, !Task.isCancelled, stand == .verbunden, basis?.sitzung == s.sitzung,
                  var b = buch, let i = b.ausgang.firstIndex(of:a) else { return }
            do {
                ohneBeleg.remove(a.nummer)
                let neu = a.phase == "lokal" || wiederholen == a
                let paket = neu ? String(decoding: try JSONEncoder().encode(a.ziel),as:UTF8.self) : ""
                if neu {
                    b.ausgang[i].phase = "versucht"
                    try b.speichern(ort)
                    buch = b
                }
                let post = Post(version:1,sitzung:s.sitzung,nummer:a.nummer,modus:neu ? "setzen" : "beleg",paket:paket)
                let beleg: Beleg = try await frage(.basisPosten,post)
                guard start == anmeldung, basis?.sitzung == s.sitzung, beleg.nummer == a.nummer else { return }
                if beleg.status == "gespeichert" {
                    // Ein alter Beleg beweist keinen aktuellen Aufgabenstand.
                    let folge = aufgabenFolge
                    let neu: MeineBasis = try await frage(.basisLesen,BasisSitzung(sitzung:s.sitzung))
                    guard start == anmeldung, basis?.sitzung == s.sitzung, folge == aufgabenFolge,
                          neu.sitzung == s.sitzung, neu.kosten == 0, neu.eingeschraenkt != true,
                          var jetzt = buch, jetzt.ausgang.contains(where: { $0.nummer == a.nummer }) else { return }
                    let z = a.ziel
                    var abschliessen: String?
                    if let ist = neu.aufgaben.first(where: { $0.platz == z.platz }),
                       ist.titel == z.titel, ist.status == z.status, (ist.tag ?? "") == z.tag, (ist.uhr ?? "") == z.uhr {
                        abschliessen = a.nummer
                    } else {
                        guard let j = jetzt.ausgang.firstIndex(where: { $0.nummer == a.nummer }) else { return }
                        jetzt.ausgang[j].phase = "konflikt"
                    }
                    try jetzt.laden(neu, abschliessen: abschliessen)
                    try jetzt.speichern(ort)
                    buch = jetzt
                    basis = neu
                    aufgabenGelesen = true
                    if !jetzt.offen {
                        lokaleAntwort = z.titel + (z.status == "fertig" ? " erledigt." : " gespeichert.") +
                            (z.termin.isEmpty ? "" : " " + z.termin + ".") + " Vom Nova-Server bestätigt."
                    }
                } else if !neu && beleg.status == "unbekannt" && buch?.ausgang.contains(a) == true {
                    ohneBeleg.insert(a.nummer)
                    lokaleAntwort = "Kein Beleg vorhanden. Unter Aufgaben kannst du diese Änderung erneut senden."
                } else if beleg.status == "konflikt" || beleg.status == "voll" {
                    guard var jetzt = buch, let j = jetzt.ausgang.firstIndex(where: { $0.nummer == a.nummer }) else { return }
                    jetzt.ausgang[j].phase = "konflikt"
                    try jetzt.speichern(ort)
                    buch = jetzt
                    _ = await basisLaden()
                }
            } catch {
                if start == anmeldung { lokaleAntwort = "Abgleich nicht bestätigt. Lokaler Stand bleibt erhalten." }
                return
            }
        }
    }

    private var anmeldung = 0

    // Die Systemabfrage kann die App kurz inaktiv machen. Nur ein echter Wechsel
    // in den Hintergrund erlaubt beim nächsten Öffnen wieder einen automatischen Versuch.
    private var startAnmeldungOffen = true
    private var netzVorFreigabeFehlt = false

    /// Das iPhone meldet wieder Netz, während nur die lokalen Aufgaben offen sind.
    /// Das beweist nicht, dass der Nova-Server erreichbar ist, und es wird dabei nichts gesendet.
    @Published private(set) var netzWiederDa = false

    func netzVerloren() { netzWiederDa = false }

    /// Der eine Satz für die lokale Ansicht: was gilt und was der nächste Schritt ist. Ohne Aufgabentitel.
    var lokalerSchritt: String {
        let zahl = buch?.ausgang.count ?? 0
        let was = zahl == 1 ? "deine Änderung" : "deine \(zahl) Änderungen"
        let bleibt = zahl == 1 ? "Deine Änderung bleibt" : "Deine \(zahl) Änderungen bleiben"
        if basisLaedt { return "Ich melde dich bei Nova an. Dein Stand auf diesem iPhone bleibt dabei erhalten." }
        if netzWiederDa {
            return "Das iPhone hat wieder Netz. Melde dich mit Face ID an, dann " +
                (zahl == 0 ? "siehst du wieder den Stand vom Nova-Server." : "gleicht Nova \(was) ab.")
        }
        return zahl == 0 ? "Du bist offline. Sobald du wieder Netz hast, kannst du dich hier anmelden."
            : "Du bist offline. " + bleibt + " auf diesem iPhone, bis du dich wieder anmeldest."
    }

    /// Aus den lokalen Aufgaben heraus anmelden und abgleichen. Dieselbe Anmeldung mit Face ID wie sonst,
    /// keine gespeicherte Freigabe. Scheitert sie, bleibt die lokale Liste offen und nichts geht verloren.
    func lokalAnmelden() async {
        guard nurAufgaben else { return }
        let start = anmeldung
        await anmelden(ausLokal: true)
        // Erst nach bestätigter Anmeldung derselben Sitzung. Der Abgleich nutzt den bestehenden Belegweg.
        if start == anmeldung, !nurAufgaben, basis != nil { await abgleichen() }
    }

    func netzZurueck() async {
        if nurAufgaben {
            // Kein stiller Abgleich: Die lokale Öffnung ist keine Anmeldung beim Nova-Server.
            netzWiederDa = true
            return
        }
        if basis == nil {
            // Genau ein neuer Anlauf, nur wenn noch gar keine Freigabe angefordert wurde.
            guard netzVorFreigabeFehlt, !basisLaedt else { return }
            await anmelden()
        } else {
            await auffrischen()
        }
        guard basis != nil else { return }
        await abgleichen()
        await tagesblickSenden()
    }

    @discardableResult
    func beimOeffnenAnmelden() -> Task<Void, Never>? {
        guard !nurAufgaben, startAnmeldungOffen, gekoppelt, basis == nil, !basisLaedt else { return nil }
        startAnmeldungOffen = false
        let start = anmeldung
        return Task { [weak self] in
            guard let self, self.anmeldung == start, !Task.isCancelled else { return }
            await self.anmelden()
        }
    }


    // Nur die direkte, zur aktuellen Chatfrage gehörende Antwort erhält eine
    // flüchtige Freigabe. Ein geladener Verlauf erzeugt niemals eine Freigabe.
    private var direkteAntwort: Beitrag?

    func darfCedarLesen(_ antwort: Beitrag) -> Bool {
        antwort.vonNova && antwort.vorgang != nil && direkteAntwort == antwort &&
            gespraech.beitraege.last == antwort
    }

    private func alterAntworttext(_ text: String) -> Bool {
        gespraech.beitraege.contains { $0.vonNova && $0.text == text && !darfCedarLesen($0) }
    }

    func vorlesen(_ text: String, antwort quelle: Beitrag? = nil) async -> SprachAntwort {
        let ersatz = SprachAntwort(status: "lokal", ton: Data())
        if let quelle {
            guard quelle.text == text, darfCedarLesen(quelle) else { return ersatz }
        } else if alterAntworttext(text) {
            return ersatz
        }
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

    func anmelden() async { await anmelden(ausLokal: false) }

    private func anmelden(ausLokal: Bool) async {
        guard nurAufgaben == ausLokal, gekoppelt, !basisLaedt, basis == nil else { return }
        startAnmeldungOffen = false
        netzVorFreigabeFehlt = false
        var angefragt = false
        let start = anmeldung
        basisLaedt = true
        basisMeldung = ""
        defer {
            if start == anmeldung {
                if basis == nil { hausAnmeldung.beenden() }
                basisLaedt = false
            }
        }
        do {
            let fragezeichen: BasisAnfang = try await frage(.basisAnfrage, Leer())
            guard start == anmeldung, nurAufgaben == ausLokal else { return }
            guard !Task.isCancelled else { return }
            angefragt = true
            let neu: MeineBasis = try await frage(.basisStart, fragezeichen, mit: .freigabe,
                                                 anzeige: "Nova öffnen und freigegebenes Licht und Szenen in dieser Sitzung steuern")
            guard start == anmeldung, gekoppelt, let geraet = kopplung?.geraet,
                  nurAufgaben == ausLokal, !Task.isCancelled else { return }
            guard neu.kosten == 0, !neu.sitzung.isEmpty else {
                basisMeldung = "Anmeldung nicht bestätigt. Bitte erneut prüfen."
                if ausLokal { lokaleAntwort = "Die Anmeldung wurde nicht bestätigt. Deine Liste auf diesem iPhone bleibt, wie sie ist." }
                return
            }
            try hausAnmeldung.bestaetigen(geraet: geraet, sitzung: neu.sitzung)
            if ausLokal {
                // Erst die bestätigte Anmeldung beendet den lokalen Modus. Die Datei bleibt die Quelle der Änderungen.
                nurAufgaben = false
                netzWiederDa = false
                chatEntwurf = ""
                lokaleAntwort = ""
            }
            basis = neu
            aufgabenGelesen = einlesen(neu)
            entwuerfeOeffnen()
            await auffrischen()
        } catch {
            if start == anmeldung, ausLokal, nurAufgaben {
                switch error {
                case NovaFehler.abgelehnt(.geraetGesperrt), NovaFehler.abgelehnt(.unbekanntesGeraet):
                    lokaleAntwort = "Der Nova-Server lässt dieses Gerät nicht mehr zu. Deine Liste bleibt auf diesem iPhone. Prüfe am Nova-Server unter „Deine Geräte“."
                case NovaFehler.nichtErreichbar:
                    netzWiederDa = false
                    lokaleAntwort = "Der Nova-Server ist noch nicht erreichbar. Deine Liste bleibt auf diesem iPhone. Versuch es später noch einmal."
                case is SchluesselFehler:
                    lokaleAntwort = "Nicht angemeldet. Es wurde nichts abgeglichen. Deine Liste bleibt auf diesem iPhone."
                default:
                    lokaleAntwort = "Die Anmeldung hat nicht geklappt. Es wurde nichts abgeglichen. Deine Liste bleibt auf diesem iPhone."
                }
            } else if start == anmeldung {
                switch error {
                case NovaFehler.abgelehnt(.geraetGesperrt), NovaFehler.abgelehnt(.unbekanntesGeraet):
                    basisMeldung = "Dieses Gerät hat keinen Zugang mehr."
                case NovaFehler.nichtErreichbar:
                    netzVorFreigabeFehlt = !angefragt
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
        hausAnmeldung.beenden()
        startAnmeldungOffen = beimNaechstenOeffnen
        netzVorFreigabeFehlt = false
        frischtAuf = false
        zuletztVollstaendig = nil
        direkteAntwort = nil
        tagUnterwegs = nil
        let alt = basis?.sitzung
        direkterStart = nil
        gedankenArbeit?.cancel()
        gedankenArbeit = nil
        entwuerfeSichern()
        anmeldung += 1
        letzteNetzantwort = 0
        laeuftAb = false
        if nurAufgaben { chatEntwurf = "" }
        buch = nil
        lokaleAntwort = ""
        nurAufgaben = false
        netzWiederDa = false
        gleichtAb = false
        ohneBeleg.removeAll()
        prueftAuftrag = false
        basis = nil
        aufgabenVeraltet()
        basisLaedt = false
        basisMeldung = hinweis
        unterwegs = nil
        hausHinweis = nil
        hausAnmeldefehler = nil
        hausZeit = nil
        hausLiest = false
        hausTakt = HausTakt()
        hausPauseBis = nil
        raumFreigabe?.beenden()
        raumFreigabe = nil
        schaltetGerade = 0
        pushZuruecksetzen()
        messungen = []
        raeume = nil
        gespraech.leeren()
        auftragsliste = Auftragsliste()
        kartenFolge += 1
        vorschlag = nil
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
        let folge = aufgabenFolge
        aufgabenGelesen = false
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
            guard folge == aufgabenFolge else {
                basisMeldung = "Der Aufgabenstand ist unklar. Bitte aktualisieren."
                return false
            }
            basis = neu
            aufgabenGelesen = einlesen(neu)
            guard aufgabenGelesen else {
                basisMeldung = neu.eingeschraenkt == true ? neu.hinweis : "Aufgabenstand unklar. Bitte aktualisieren."
                return false
            }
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
                        guard folge == aufgabenFolge else {
                            basisMeldung = "Der Aufgabenstand ist unklar. Bitte aktualisieren."
                            return false
                        }
                        basis = frisch
                        aufgabenGelesen = einlesen(frisch)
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
    private var letzteNetzantwort = 0

    // Die Laufnummer folgt dem Versand. Ein älteres Paket kann später ankommen.
    private func verbindungMelden(_ neu: VerbindungsStand, fuer anfrage: Kopplung) {
        guard anfrage.bestaetigt, kopplung?.geraet == anfrage.geraet,
              anfrage.laufnummer > letzteNetzantwort else { return }
        letzteNetzantwort = anfrage.laufnummer
        if neu == .nichtErreichbar { aufgabenVeraltet() }
        if neu == .verbunden && abgewiesen { abgewiesen = false }              // nur eine bestätigte Antwort hebt die Abweisung auf
        if stand != neu { stand = neu }
    }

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
            case .verlaufHolen, .fragenHolen, .basisLesen, .hausHolen, .projekteHolen,
                 .kontenHolen, .tagesblickSenden, .pushAbmelden: break
            default: throw NovaFehler.abgelehnt(.zaehlerAlt)
            }
            return try await einmal(art, inhalt, mit: schluessel, anzeige: anzeige)
        }
    }

    private func einmal<Inhalt: Codable, Daten: Decodable>(_ art: NachrichtArt, _ inhalt: Inhalt, mit schluessel: SchluesselArt,
                                                           anzeige: String, raum: RaumFreigabe? = nil) async throws -> Daten {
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
        let raumLampe: Kachel?
        if let raum {
            guard art == .hausSchalten, schluessel == .freigabe, raum === raumFreigabe,
                  let auftrag = inhalt as? HausSchalten, let lampe = raum.entnehmen(auftrag) else {
                throw CancellationError()
            }
            raumLampe = lampe
        } else {
            raumLampe = nil
        }
        func pruefeRaum() throws {
            // Zwischen dem Tipp und der Bestätigung kann die Freigabezeit enden.
            if art == .hausSchalten {
                guard hausZugang, gemerkt.geraet == kopplung?.geraet else { throw CancellationError() }
            }
            if art == .hausSchalten, raumLampe == nil {
                guard let auftrag = inhalt as? HausSchalten, schluessel == .freigabe,
                      let lampe = hausKachel(auftrag.kennung),
                      darfSchalten(lampe, Schaltwunsch(aktion: auftrag.aktion, wert: auftrag.wert))
                else { throw CancellationError() }
            }
            if let lampe = raumLampe, let auftrag = inhalt as? HausSchalten {
                guard raum === raumFreigabe, basis?.hausFest == true, hausHinweis == nil,
                      HausRegeln.aktuell(hausZeit, jetzt: Date()),
                      HausRegeln.freigegeben(lampe, Schaltwunsch(aktion: auftrag.aktion, wert: 0), zur: raumUhr())
                else { throw CancellationError() }
            }
        }
        try pruefeRaum()
        let kontext = try hausAnmeldung.fuerNachricht(art, mit: schluessel, geraet: gemerkt.geraet,
                                                       sitzung: basis?.sitzung)
        func signieren() async throws -> String {
            // Auch ein anderer Aufrufer darf auf keinem realen Gerät ein Ja
            // unterschreiben. Die Testleitung simuliert ohne Signaturschlüssel.
            if art == .auftragAntwort {
                guard schluessel == .geraet, let wahl = inhalt as? AuftragAntwort,
                      wahl.entscheidung == "nein" else { throw CancellationError() }
            }
            if let kontext {
                try Task.checkCancellation()
                do {
                    return try await Task.detached {
                        try Schluesselbund.unterschreiben(text, mit: .freigabe, anzeige: anzeige, kontext: kontext)
                    }.value
                } catch where art == .hausSchalten {
                    if anfang == anmeldung { hausAnmeldung.beenden() }
                    throw HausAnmeldung.Fehler.gesperrt
                }
            }
            return try await Task.detached {
                try Schluesselbund.unterschreiben(text, mit: schluessel, anzeige: anzeige)
            }.value
        }
        #if APP_TESTS && targetEnvironment(simulator)
        let unterschrift = simulation ? "" : try await signieren()
        #else
        let unterschrift = try await signieren()
        #endif
        freigeben()
        guard anfang == anmeldung, !Task.isCancelled else { throw CancellationError() }

        try pruefeRaum()
        if let wahl = inhalt as? AuftragAntwort, wahl.entscheidung == "ja" {
            guard prueftAuftrag, auftragsliste.imVersand(wahl.nummer), stand == .verbunden, gemerkt.geraet == kopplung?.geraet,
                  basis != nil, auftragsliste.sichtbar.contains(where: {
                      $0.nummer == wahl.nummer && $0.pruefwert == wahl.pruefwert && $0.aktuell(raumUhr())
                  }) else { throw CancellationError() }
        }
        let roh: Data
        do {
            let nachricht = Nachricht(koerper: text, unterschrift: unterschrift)
            if gemerkt.heimWLAN == true {
                guard gemerkt.erlaubt, gemerkt.bestaetigt || [.geraetAnmelden,.geraetOeffnen,.fragenHolen].contains(art)
                else { throw VerbindungsFehler.adresse }
                guard let direkt = verbindung as? Heimleitung else { throw VerbindungsFehler.adresse }
                roh = try await direkt.sendeHeim(nachricht, an: gemerkt)
            } else {
                roh = try await verbindung.sende(nachricht, an: gemerkt.adresse, fingerabdruck: gemerkt.fingerabdruck)
            }
        } catch {
            guard anfang == anmeldung else { throw CancellationError() }
            if art == .hausHolen && Task.isCancelled { throw CancellationError() }
            verbindungMelden(.nichtErreichbar, fuer: gemerkt)
            throw NovaFehler.nichtErreichbar
        }
        guard anfang == anmeldung else { throw CancellationError() }
        let kopf = try JSONDecoder().decode(AntwortKopf.self, from: roh)
        guard kopf.ok else {
            if kopf.grund == .unbekanntesGeraet || kopf.grund == .geraetGesperrt {
                // Eine abgelehnte Kopplung darf keinen geschützten Entwurf überschreiben.
                stand = .abgelehnt(kopf.grund)
                abgewiesen = true
                if basis != nil { sperren("Dieses Gerät hat keinen Zugang mehr.") }
            }
            if kopf.grund == .abgelaufen && basis != nil && art != .basisAendern && art != .basisEnde {
                sperren("Deine Sitzung ist abgelaufen.")
            }
            throw NovaFehler.abgelehnt(kopf.grund)
        }
        let daten = try JSONDecoder().decode(AntwortDaten<Daten>.self, from: roh).daten
        verbindungMelden(.verbunden, fuer: gemerkt)
        return daten
    }


    /// Macht aus einem Fehler den Satz für die Oberfläche.
    private func melden(_ fehler: Error) {
        if fehler is CancellationError { return }
        switch fehler {
        case NovaFehler.abgelehnt(let grund): meldung = grund.satz
        case NovaFehler.nichtErreichbar:
            meldung = VerbindungsStand.nichtErreichbar.satz
        case NovaFehler.nichtGekoppelt: meldung = VerbindungsStand.nichtGekoppelt.satz
        case SchluesselFehler.unterschrift: meldung = "Freigabe nicht bestätigt. Es wurde nichts gesendet."
        case is SchluesselFehler: meldung = "Das iPhone konnte die Freigabe nicht prüfen."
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
        guard !gekoppelt, fachGeraet == nil, Merker.lesen()?.bestaetigt != true else {
            meldung = "Bitte trenne zuerst die bisherige Verbindung."
            return
        }
        let ziel = Kopplung(adresse: bild.adresse, fingerabdruck: bild.fingerabdruck, geraet: "",
                             bestaetigt: false, heimWLAN: bild.heimWLAN ? true : nil, laufnummer: 0)
        guard ziel.erlaubt, Koppelbild.istHex(bild.code,laenge:32) else { return }
        entwuerfeVerwerfen()
        meldung = nil
        versuch = nil
        do {
            let geraet = try Schluesselbund.anlegen(.geraet)
            let freigabe = try Schluesselbund.anlegen(.freigabe)
            let zufall = Koppelrechnung.zufall()
            kopplung = ziel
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
            bereinigungPruefen()
            umstellungNeuGekoppelt()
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
    /// Liegt ein Haken oder eine andere Änderung bisher nur auf dem iPhone, trennt erst die ausdrückliche
    /// Entscheidung. Mit den Schlüsseln ginge sonst der einzige Weg verloren, sie noch abzugleichen.
    @discardableResult
    func entkoppeln(trotzAusstehend: Bool = false) -> Bool {
        if !trotzAusstehend, let warnung = trennWarnung {
            meldung = warnung
            return false
        }
        // Zuerst auf dem iPhone selbst: iOS stellt dieser App danach nichts mehr zu, auch ohne Antwort des Servers.
        nachTrennen?()
        Privatwahl().speichern()
        // Eine ausstehende Bestätigung beim Entkoppeln nicht vortäuschen.
        entwuerfeVerwerfen()
        sperren()
        // Nur die Hinweisdatei genau dieser, jetzt gewollt getrennten Kopplung. Aufgaben und alles andere bleiben liegen.
        let hinweisName = umstellungName(kopplung ?? (ruhend ? Merker.lesen() : nil))
        Schluesselbund.entfernen(.geraet)
        Schluesselbund.entfernen(.freigabe)
        Merker.entfernen()
        ruhend = false
        abgewiesen = false
        kopplung = nil
        bereinigungPruefen()
        if !hinweisName.isEmpty { Umstellungshinweis.entfernen(hinweisName) }
        umstellungLaden()
        versuch = nil
        gespraech.leeren()
        unterwegs = nil
        vorschlag = nil
        raeume = nil
        projekte = nil
        gesamtstand = nil
        kartenSchliessen()
        stand = .nichtGekoppelt
        return true
    }

    /// Die Ansicht hängt hier die Abmeldung bei iOS ein (`Mitteilungen.abmelden`). Läuft bei jedem Trennen.
    var nachTrennen: (() -> Void)?
    @Published private(set) var trennt = false

    static let trennenOhneAbmeldung = "Getrennt. Der Nova-Server hat die Abmeldung der Mitteilungen nicht bestätigt. Dieses iPhone nimmt für Nova keine Mitteilungen mehr an. Sperre den alten Eintrag am Nova-Server unter „Deine Geräte“, sobald du ihn sicher erkennst."

    /// Trennt wie `entkoppeln`, nimmt aber vorher die Zustellkennung am Nova-Server zurück, solange die Schlüssel
    /// noch unterschreiben können. Bleibt die Bestätigung aus, wird trotzdem getrennt, und der Satz sagt das.
    /// Die Warnung vor ungesicherten Änderungen gilt unverändert und kommt vor jeder Nachricht.
    @discardableResult
    func trennen(trotzAusstehend: Bool = false) async -> Bool {
        if !trotzAusstehend, let warnung = trennWarnung {
            meldung = warnung
            return false
        }
        guard gekoppelt else { return entkoppeln(trotzAusstehend: trotzAusstehend) }
        guard !trennt else { return false }
        trennt = true
        defer { trennt = false }
        let abgemeldet = await pushAbmelden()
        guard entkoppeln(trotzAusstehend: trotzAusstehend) else { return false }
        meldung = abgemeldet ? nil : Nova.trennenOhneAbmeldung
        return true
    }

    // MARK: Gespräch

    /// Lädt die neuesten Beiträge und die offenen Fragen. Läuft beim Öffnen der App.
    func auffrischen(automatisch: Bool = false) async {
        guard gekoppelt, !frischtAuf else { return }
        // Anmeldung und Gespräch erscheinen direkt nacheinander. Nur ein erfolgreicher,
        // vollständiger Abruf derselben Sitzung darf die zweite Automatik ersetzen.
        if automatisch, basis != nil, case .verbunden = stand,
           offeneAntworten.isEmpty, !auftragsliste.wartet, chatPruefung == nil,
           unterwegs == nil, meldung == nil, let seit = zuletztVollstaendig,
           (0..<1).contains(ProcessInfo.processInfo.systemUptime - seit) { return }
        zuletztVollstaendig = nil
        let start = anmeldung
        frischtAuf = true
        defer { if start == anmeldung { frischtAuf = false } }
        do {
            let verlauf: Verlauf = try await frage(.verlaufHolen, VerlaufHolen(vor: 0, anzahl: Gespraech.seite))
            guard start == anmeldung else { return }
            gespraech.uebernehmen(verlauf)
            let folge = kartenFolge
            let liste: Fragen = try await frage(.fragenHolen, Leer())
            guard start == anmeldung else { return }
            // Eine inzwischen beantwortete Karte oder ein neuer Abbruch hat Vorrang.
            // Auch den dazugehörigen Hinweis darf die alte Liste nicht löschen.
            guard folge == kartenFolge else { return }
            kartenZeigen(liste.fragen)
            let vollstaendig = auftragsliste.abgleichen(liste)
            umstellungAufnehmen(liste, vollstaendig: vollstaendig)
            guard vollstaendig else {
                meldung = "Der Kartenstand ist unvollständig. Bitte erneut prüfen."
                return
            }
            offeneAntworten.removeAll()
            zuletztVollstaendig = ProcessInfo.processInfo.systemUptime
            meldung = nil
        } catch {
            guard start == anmeldung else { return }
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

    /// Schickt einen Text an Nova und wartet auf die Antwort. Rückgabe bedeutet nur, dass das Senden begonnen hat.
    func senden(_ roh: String, gesprochen: Bool, nachAbbruch: Bool = false) -> Bool {
        let text = Gespraech.bereinigt(roh)
        guard gekoppelt, (nurAufgaben || !nurSortieren), basis?.eingeschraenkt != true, unterwegs == nil,
              chatEntwurf == roh, !chatUngeklaert, (!nachAbbruchGeaendert || nachAbbruch), !text.isEmpty, Gespraech.passt(text) else { return false }
        let start = anmeldung
        if let lokal = eigen(text) { return lokal }
        lokaleAntwort = ""
        let vorher = chatPruefung
        let vorgang = basis?.fortsetzen == true ? UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() : nil
        chatPruefung = ChatPruefung(text: text, nach: gespraech.beitraege.last?.nr ?? 0, vorgang: vorgang)
        if kopplung?.geraet.isEmpty == false && !entwuerfeSichern() {
            chatPruefung = vorher
            meldung = "Ich kann den Entwurf nicht sicher ablegen. Ich habe ihn nicht gesendet."
            return false
        }
        direkteAntwort = nil
        unterwegs = text
        vorschlag = nil
        meldung = nil
        Task {
            do {
                // Ausschließlich die Eingabe, ohne Kalenderanhänge oder Folgeautomatik.
                guard start == anmeldung else { return }
                let antwort: ChatAntwort = try await frage(.chatSenden, ChatSenden(text: text, eingabe: gesprochen ? "sprache" : "text", vorgang: vorgang))
                guard start == anmeldung else { return }
                if let vorgang {
                    guard antwort.beitrag.vorgang == vorgang, antwort.antwort.vorgang == vorgang else {
                        throw URLError(.cannotParseResponse)
                    }
                }
                if antwort.ausgefuehrt { aufgabenVeraltet() }
                chatPruefung = nil
                if chatEntwurf == roh { chatEntwurf = "" }
                entwuerfeSichern()
                gespraech.aufnehmen([antwort.beitrag, antwort.antwort])
                if vorgang != nil, antwort.beitrag.wer == "nutzer", antwort.beitrag.text == text,
                   antwort.antwort.vonNova, antwort.antwort.nr > antwort.beitrag.nr {
                    direkteAntwort = antwort.antwort
                }
                vorschlag = antwort.vorschlag
                if let karte = antwort.auftrag {
                    kartenFolge += 1
                    auftragsliste.aufnehmen(karte)
                }
            } catch {
                guard start == anmeldung else { return }
                aufgabenVeraltet()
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

    #if APP_TESTS && targetEnvironment(simulator)
    // Ausschließlich für die Testleitung. Ohne vorgegebene Prüfergebnisse keine Zustimmung.
    var testPruefen: ((String) async -> Bool)?
    #endif
    // Ein Push kann nur eine frisch gelesene Karte der laufenden Sitzung öffnen.
    func karteAusHinweis(_ weg: EntscheidungsHinweis) -> AuftragKarte? {
        guard gekoppelt, let s = basis, s.eingeschraenkt != true, stand == .verbunden,
              !frischtAuf, !basisLaedt, !kartenstandFehlt else { return nil }
        return weg.finden(auftragsliste, jetzt: raumUhr())
    }

    private var prueftAuftrag = false
    func auftragBeantworten(_ offen: AuftragKarte, ja: Bool) async {
        guard gekoppelt, let s = basis, !prueftAuftrag, auftragsliste.sichtbar.contains(offen),
              !auftragsliste.gesperrt(offen) else { return }
        let start = anmeldung
        let geraet = kopplung?.geraet
        func gueltig() -> Bool {
            start == anmeldung && basis?.sitzung == s.sitzung && geraet == kopplung?.geraet &&
            stand == .verbunden && !kartenstandFehlt && s.eingeschraenkt != true && !Task.isCancelled &&
            offen.aktuell(raumUhr()) && auftragsliste.sichtbar.contains(offen) && !auftragsliste.gesperrt(offen)
        }
        prueftAuftrag = true
        defer { if start == anmeldung { prueftAuftrag = false } }
        if ja {
            guard gueltig() else { meldung = "Freigabe nicht möglich. Bitte den Stand prüfen."; return }
            #if APP_TESTS && targetEnvironment(simulator)
            guard simulation, let testPruefen, await testPruefen("Gesicht"), gueltig(),
                  await testPruefen("Code"), gueltig() else { return }
            #else
            meldung = "Übergabe gesperrt. Der persönliche Nachweis fehlt."
            return
            #endif
        }
        guard auftragsliste.beginnen(offen) else { return }
        kartenFolge += 1
        // Ein während des Versands gestarteter Abruf ist bei Antwortverlust
        // kein Beleg dafür, dass erneut entschieden werden darf.
        defer { if start == anmeldung { kartenFolge += 1 } }
        do {
            let inhalt = AuftragAntwort(fassung: ja ? 1 : nil, nummer: offen.nummer, pruefwert: offen.pruefwert, entscheidung: ja ? "ja" : "nein")
            let ergebnis: AuftragErgebnis = try await frage(.auftragAntwort, inhalt, mit: ja ? .freigabe : .geraet,
                                                            anzeige: "Diesen einzelnen Auftrag an Zero senden")
            guard start == anmeldung else { return }
            guard ergebnis.entscheidung == inhalt.entscheidung, ergebnis.abgelegt == ja else {
                auftragsliste.offenLassen(offen)
                return
            }
            auftragsliste.erledigt(offen.nummer, ergebnis.entscheidung)
            gespraech.aufnehmen([ergebnis.antwort])
        } catch {
            guard start == anmeldung else { return }
            auftragsliste.offenLassen(offen)
        }
    }

    // MARK: Haus

    @Published private(set) var pushStatus = "Anmeldung für Mitteilungen noch offen."
    private var pushFolge = 0

    func pushZuruecksetzen() {
        pushFolge += 1
        pushStatus = "Anmeldung für Mitteilungen noch offen."
    }

    func pushAnmelden(_ kennung: String) async {
        guard gekoppelt, basis != nil, !kennung.isEmpty, !trennt, !abgewiesen else { return }
        pushFolge += 1
        let versuch = pushFolge
        let start = anmeldung
        pushStatus = "Ich prüfe die Anmeldung für Mitteilungen."
        let thema = Bundle.main.bundleIdentifier ?? ""
        let beleg: Leer? = try? await frage(.pushAnmelden, PushAnmelden(kennung: kennung, thema: thema))
        guard start == anmeldung, versuch == pushFolge else { return }
        pushStatus = beleg == nil ? "Der Nova-Server hat die Anmeldung noch nicht bestätigt."
                                  : "Der Nova-Server hat die Anmeldung bestätigt. Eine Zustellung ist damit noch nicht geprüft."
    }

    /// Nimmt die Zustellkennung dieses Geräts am Nova-Server zurück. Braucht keine Anmeldung, nur den Geräteschlüssel.
    /// `true` nur mit bestätigter Antwort.
    func pushAbmelden() async -> Bool {
        guard gekoppelt else { return false }
        pushFolge += 1
        let beleg: Leer? = try? await frage(.pushAbmelden, Leer())
        if beleg != nil { pushStatus = "Mitteilungen sind am Nova-Server abgemeldet." }
        return beleg != nil
    }

    /// Der Nova-Server hat dieses Gerät als gesperrt oder unbekannt abgewiesen. Bleibt bestehen, auch wenn danach
    /// nur noch „nicht erreichbar“ gemeldet wird. Erst eine bestätigte Antwort oder ein neues Koppeln hebt es auf.
    @Published private(set) var abgewiesen = false

    /// Nur ein gekoppeltes, nicht abgewiesenes iPhone holt sich eine Zustellkennung.
    var mitteilungenMoeglich: Bool { gekoppelt && !abgewiesen }

    @Published private(set) var abgleich = ""
    private var tagUnterwegs: String?
    private var bereinigung: KalenderText?

    private func bereinigungPruefen() {
        tagUnterwegs = nil
        guard let k = kopplung, k.bestaetigt else {
            bereinigung = nil
            abgleich = ""
            return
        }
        let stand = KalenderText(geraet: k.geraet, fingerabdruck: k.fingerabdruck)
        bereinigung = stand
        abgleich = stand.offen ? KalenderText.wartet : ""
    }

    func tagesblickSenden(manuell: Bool = false) async {
        guard let stand = bereinigung, tagUnterwegs == nil else { return }
        if manuell { stand.vormerken() }
        guard stand.offen else { return }
        abgleich = KalenderText.wartet
        guard gekoppelt, basis != nil, !Task.isCancelled else { return }
        let start = anmeldung
        let anfrage = TagesblickSenden()
        tagUnterwegs = anfrage.probe
        defer { if tagUnterwegs == anfrage.probe { tagUnterwegs = nil } }
        let beleg: TagesblickAblage? = try? await frage(.tagesblickSenden, anfrage)
        guard start == anmeldung, tagUnterwegs == anfrage.probe, basis != nil,
              !Task.isCancelled, stand.quittieren(beleg, fuer: anfrage) else { return }
        abgleich = "Serverübersicht geleert"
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
        guard gekoppelt, basis != nil else { return false }
        let start = anmeldung
        let inhalt = BrowserEingabe(was: was, x: x, y: y, text: text, taste: taste)
        return await BrowserSchutz.senden(inhalt) { anfrage in
            guard start == self.anmeldung, self.basis != nil else { return false }
            let ergebnis: Leer? = try? await self.frage(.browserEingabe, anfrage)
            return ergebnis != nil
        }
    }

    func browserBeenden() async {
        guard gekoppelt else { return }
        let _: Leer? = try? await frage(.browserEnde, Leer())
    }

    private var standFolge = 0
    var nachrichtUnbestaetigt: Bool { chatPruefung != nil || unterwegs != nil }

    func keineOffenenVorgaenge(_ bericht: StandGesamt, am jetzt: Date) -> Bool {
        gesamtstand == bericht && stand == .verbunden && !kartenstandFehlt && bericht.frisch(am: jetzt) &&
            bericht.ohneOffeneEintraege && !nachrichtUnbestaetigt && fragen.isEmpty &&
            offeneAntworten.isEmpty && weggelegt.isEmpty && auftragsliste.offen.isEmpty
    }

    func projekteLaden() async {
        guard gekoppelt, basis != nil else { return }
        let start = anmeldung
        standFolge += 1
        let versuch = standFolge
        do {
            let antwort: Projekte = try await frage(.projekteHolen, Leer())
            guard start == anmeldung, versuch == standFolge else { return }
            projekte = antwort.projekte
            gesamtstand = antwort.stand
            if stand == .verbunden && !kartenstandFehlt { meldung = nil }
        } catch {
            guard start == anmeldung, versuch == standFolge else { return }
            projekte = nil
            gesamtstand = nil
            melden(error)
        }
    }

    private var hausFolge = 0
    private var hausLiest = false
    private var hausTakt = HausTakt()
    private(set) var hausPauseBis: Date?
    // Die Zeit liest nur die lokale Timeline. Unveränderte Abrufe zeichnen nicht die ganze App neu.
    private(set) var hausZeit: Date?
    var schaltzeit: Bool { HausRegeln.schaltzeit(raumUhr()) }
    var hausZugang: Bool {
        gekoppelt && basis?.hausFest == true && basis?.eingeschraenkt != true &&
        hausAnmeldefehler == nil && !abgewiesen && !trennt
    }

    func hausKachel(_ kennung: String) -> Kachel? {
        raeume?.lazy.flatMap(\.geraete).first { $0.kennung == kennung }
    }

    private func darfSchalten(_ kachel: Kachel, _ wunsch: Schaltwunsch) -> Bool {
        hausZugang && hausHinweis == nil &&
        HausRegeln.aktuell(hausZeit, jetzt: Date()) && hausKachel(kachel.kennung) == kachel &&
        HausRegeln.freigegeben(kachel, wunsch, zur: raumUhr())
    }

    func hausBeobachten(automatisch: Bool) async {
        let start = anmeldung
        await hausLaden()
        while automatisch, !Task.isCancelled, start == anmeldung, hausZugang {
            let licht = raeume?.contains(where: { !$0.geraete.isEmpty }) == true
            let pause = hausTakt.pause(licht: licht, stromsparen: ProcessInfo.processInfo.isLowPowerModeEnabled)
            do { try await Task.sleep(nanoseconds: pause) } catch { return }
            guard !Task.isCancelled, start == anmeldung else { return }
            await hausLaden(leise: true)
        }
    }

    private func hausUnklar(_ grund: String, fehler: Error? = nil) {
        hausTakt.gelesen(erfolg: false, geaendert: false)
        hausZeit = nil
        messungen = []
        raeume = []
        if let fehler, case NovaFehler.abgelehnt(.zuVieleNachrichten) = fehler {
            hausPauseBis = Date().addingTimeInterval(60)
            hausHinweis = grund + " Nova braucht eine Minute Pause."
        } else {
            hausHinweis = grund
        }
    }

    /// Ein Fehler darf keinen alten Messwert als aktuell stehen lassen.
    func hausLaden(leise: Bool = false) async {
        guard !Task.isCancelled, hausZugang, schaltetGerade == 0,
              !hausLiest || !leise, (hausPauseBis?.timeIntervalSinceNow ?? 0) <= 0 else { return }
        hausFolge += 1
        let versuch = hausFolge
        let start = anmeldung
        let vorher = schaltungen
        hausLiest = true
        defer { if start == anmeldung && versuch == hausFolge { hausLiest = false } }
        do {
            let haus: HausStand = try await frage(.hausHolen, Leer())
            guard start == anmeldung, basis?.hausFest == true, vorher == schaltungen, versuch == hausFolge,
                  !Task.isCancelled else { return }
            hausUebernehmen(haus, leise: leise)
        } catch {
            guard start == anmeldung, vorher == schaltungen, versuch == hausFolge, !Task.isCancelled else { return }
            hausUnklar("Keine aktuellen Hausdaten. Bitte erneut prüfen.", fehler: error)
        }
    }

    private var schaltungen = 0
    @Published private(set) var schaltetGerade = 0
    private var raumFreigabe: RaumFreigabe?

    /// Ein Raumtipp bleibt bis zum Nachlesen gesperrt. Es gibt keinen
    /// Sammelbefehl an das Haus und keinen zweiten Sendeversuch.
    func raumSchalten(_ plan: RaumSchaltung) async {
        guard schaltetGerade == 0, !Task.isCancelled else { return }
        guard hausZugang, hausHinweis == nil,
              let raeume, plan == RaumSchaltung(plan.raum, in: raeume, einschalten: plan.einschalten),
              HausRegeln.aktuell(hausZeit, jetzt: Date()),
              plan.ziele.allSatisfy({ HausRegeln.freigegeben($0, plan.wunsch, zur: raumUhr()) }) else {
            meldung = "Raumlicht nicht freigegeben oder Stand zu alt. Bitte erneut prüfen."
            return
        }
        let start = anmeldung
        let freigabe = RaumFreigabe(plan)
        schaltungen += 1
        schaltetGerade += 1
        raumFreigabe = freigabe
        meldung = nil
        defer {
            freigabe.beenden()
            if start == anmeldung {
                schaltetGerade -= 1
                raumFreigabe = nil
            }
        }

        let beschreibung = plan.raum.rawValue + (plan.einschalten ? " ganz einschalten" : " ganz ausschalten")
        var bestaetigt = 0
        var begonnen = false
        do {
            try Task.checkCancellation()
            let vorab: HausStand = try await frage(.hausHolen, Leer())
            guard start == anmeldung, basis?.hausFest == true else { return }
            try Task.checkCancellation()
            hausUebernehmen(vorab)
            guard hausHinweis == nil, let neueRaeume = self.raeume,
                  plan == RaumSchaltung(plan.raum, in: neueRaeume, einschalten: plan.einschalten) else {
                meldung = "Der Raum hat sich geändert. Bitte nochmals prüfen."
                return
            }
            for lampe in plan.ziele {
                guard start == anmeldung else { return }
                try Task.checkCancellation()
                let auftrag = HausSchalten(kennung: lampe.kennung, aktion: plan.wunsch.aktion, wert: 0)
                begonnen = true
                let antwort: Geschaltet = try await einmal(.hausSchalten, auftrag, mit: .freigabe,
                                                            anzeige: beschreibung, raum: freigabe)
                guard start == anmeldung else { return }
                guard basis?.hausFest == true, plan.bestaetigt(antwort.geraet, fuer: lampe),
                      let stand = self.raeume else { throw NovaFehler.nichtErreichbar }
                // Jede bestätigte Lampe direkt anzeigen, ohne die restlichen Lampen abzuwarten.
                self.raeume = HausRegeln.ersetzt(stand, durch: antwort.geraet)
                bestaetigt += 1
            }
            freigabe.beenden()
            try Task.checkCancellation()
            // Auch vorher schon passende Lampen können sich inzwischen geändert haben.
            let haus: HausStand = try await frage(.hausHolen, Leer())
            guard start == anmeldung, basis?.hausFest == true else { return }
            hausUebernehmen(haus)
            guard hausHinweis == nil, plan.raum.finden(in: haus.raeume) != nil else {
                throw NovaFehler.nichtErreichbar
            }
            let abgleich = Lichtabgleich.raum(plan)
            if !abgleich.bestaetigt(in: haus.raeume) {
                meldung = "Das Licht im \(plan.raum.rawValue) weicht noch vom Wunsch ab. Bitte prüfe die Lampen."
                lichtabgleich = abgleich
            }
        } catch {
            guard start == anmeldung else { return }
            if !begonnen && Task.isCancelled { return }
            if error is HausAnmeldung.Fehler {
                hausAnmeldefehler = "\(bestaetigt) von \(plan.ziele.count) Änderungen bestätigt. Bitte Nova neu entsperren und den Raum prüfen."
                return
            }
            let stand = bestaetigt == plan.ziele.count ? "Endstand unklar." :
                "\(bestaetigt) von \(plan.ziele.count) Änderungen bestätigt."
            hausUnklar("\(plan.raum.rawValue) · \(stand) Ich schalte nicht erneut. Bitte den Zustand prüfen.", fehler: error)
        }
    }

    private func hausUebernehmen(_ haus: HausStand, leise: Bool = false) {
        // Vor dem Filtern prüfen. Auch ein ausgeblendetes Gerät könnte dieselbe Kennung tragen.
        let ziele = haus.raeume.flatMap(\.geraete).map(\.kennung)
        let namen = haus.raeume.map { LichtRaum(name: $0.name)?.rawValue ?? $0.name }
        guard Set(ziele).count == ziele.count, !ziele.contains(""),
              Set(namen).count == namen.count, !namen.contains(""),
              haus.hinweis.isEmpty || haus.hinweis == "sperre_unklar" else {
            hausUnklar("Geräte oder Räume sind nicht eindeutig. Bitte erneut prüfen.")
            return
        }
        let werte = (haus.messwerte ?? []).filter { ["wetter", "temperatur"].contains($0.art) }
        let neu: [Raum] = haus.raeume.compactMap { raum in
            let erlaubt = raum.geraete.filter { $0.art == .licht || $0.art == .szene }
            return erlaubt.isEmpty ? nil : Raum(name: raum.name, geraete: erlaubt)
        }
        let hinweis = HausRegeln.hinweis(haus.hinweis)
        hausTakt.gelesen(erfolg: hinweis == nil, geaendert: raeume != neu || !leise)
        if !HausRegeln.aktuell(hausZeit, jetzt: Date()) { objectWillChange.send() }
        hausZeit = Date()
        if messungen != werte { messungen = werte }
        if raeume != neu { raeume = neu }
        if hausHinweis != hinweis { hausHinweis = hinweis }
        if let abgleich = lichtabgleich {
            if hinweis == nil && abgleich.bestaetigt(in: neu) { meldung = nil }
        } else if !leise && meldung != nil {
            meldung = nil
        }
    }


    /// Nur bestätigte Schaltzustände anzeigen. Keine automatische Wiederholung.
    func schalten(_ kachel: Kachel, _ wunsch: Schaltwunsch) async {
        guard !Task.isCancelled, schaltetGerade == 0 else { return }
        guard darfSchalten(kachel, wunsch) else {
            meldung = "Schaltung nicht freigegeben oder Stand zu alt. Bitte erneut prüfen."
            return
        }
        let start = anmeldung
        schaltungen += 1
        schaltetGerade += 1
        defer { if start == anmeldung { schaltetGerade -= 1 } }
        do {
            let inhalt = HausSchalten(kennung: kachel.kennung, aktion: wunsch.aktion, wert: wunsch.wert)
            let ergebnis: Geschaltet = try await frage(.hausSchalten, inhalt, mit: .freigabe,
                                                         anzeige: "Lichtänderung bestätigen")
            guard start == anmeldung else { return }
            guard basis?.hausFest == true, ergebnis.geraet.art == kachel.art,
                  ergebnis.geraet.kennung == kachel.kennung, ergebnis.geraet.name == kachel.name,
                  ergebnis.geraet.erreichbar else {
                hausUnklar("Änderung nicht bestätigt. Bitte den Zustand erneut lesen.")
                return
            }
            hausTakt = HausTakt()
            if let alle = raeume {
                raeume = HausRegeln.ersetzt(alle, durch: ergebnis.geraet)
            }
            let abgleich = Lichtabgleich.lampe(kachel, wunsch)
            if kachel.art == .licht && !abgleich.bestaetigt(in: raeume ?? []) {
                meldung = "Die Lampe meldet einen anderen Zustand. Ich zeige dir, was sie bestätigt hat."
                lichtabgleich = abgleich
            } else {
                meldung = nil
            }
        } catch {
            guard start == anmeldung else { return }
            if error is HausAnmeldung.Fehler {
                hausAnmeldefehler = "Kein Schaltbefehl gesendet. Bitte Nova neu entsperren."
                return
            }
            hausUnklar("Änderung nicht bestätigt. Ich schalte nicht erneut. Bitte Zustand prüfen.", fehler: error)
        }
    }

    // MARK: Fragen

    /// Ja oder Nein zu einer Frage. Ein Ja der Stufe „Face ID“ unterschreibt der Freigabe-Schlüssel; dabei fragt das
    /// iPhone selbst nach Face ID und zeigt den Text der Frage.
    func beantworten(_ frage: Frage, ja: Bool) async {
        guard !frage.kennung.hasPrefix("nova-"), gekoppelt else { return }
        kartenLaden()
        guard !offeneAntworten.contains(frage.kennung), kartenstatus.offen(frage),
              antwortet.insert(frage.kennung).inserted else { return }
        let start = anmeldung
        kartenFolge += 1
        defer {
            if start == anmeldung {
                antwortet.remove(frage.kennung)
                kartenFolge += 1
            }
        }
        do {
            let inhalt = FrageAntwort(kennung: frage.kennung, pruefwert: frage.pruefwert, entscheidung: ja ? "ja" : "nein")
            let mitFaceId = ja && frage.stufe == .faceId
            let beleg: Entschieden = try await self.frage(.frageAntwort, inhalt, mit: mitFaceId ? .freigabe : .geraet, anzeige: frage.text)
            guard start == anmeldung else { return }
            guard beleg.entscheidung == inhalt.entscheidung else { throw URLError(.cannotParseResponse) }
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
            offeneAntworten.insert(frage.kennung)
            melden(error)
        }
    }
}
