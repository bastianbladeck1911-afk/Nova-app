// Dauerhafter Hinweis nach einer Umstellung von Nova: Frühere Auftragskarten können verfallen sein.
// Der Dienst meldet dazu nur einen Vermerk (Kennung, Zeit, Prüfwert), nie den Inhalt einer Karte.
// Die App merkt sich je Kopplung genau den letzten geprüften Vermerk und ob du ihn bestätigt hast.
// Aus dem Hinweis entsteht nie eine Karte und nie eine Nachricht an den Nova-Server. Er empfiehlt auch nicht,
// einen Auftrag blind neu zu erteilen: Was vor der Umstellung schon übergeben war, kann längst erledigt sein.
// Wird eine Kopplung gewollt getrennt, verschwindet genau ihre eine Hinweisdatei. Eine neue Kopplung merkt sich,
// seit wann es sie nach der Uhr dieses iPhones gibt. Diese Zeit ist nicht belegt (zwei verschiedene Uhren): Sie
// unterdrückt nie einen unbestätigten Hinweis, sie ergänzt ihn nur um einen Satz.
// Ist der eigene gespeicherte Stand beschädigt, bleibt die Datei unverändert liegen und der Hinweis „nicht prüfbar“
// stehen, über jeden Neustart. Nur ein gültiger, ausdrücklicher Vermerk des Dienstes ersetzt sie, und dann immer
// als sichtbarer, unbestätigter Hinweis. Aus einem beschädigten Stand wird nie „nichts gewesen“ und nie „bestätigt“.
import Foundation

/// Prüfung des Vermerks aus dem Vertrag (Vertrag/Nachrichten.swift).
extension Umstellungsvermerk {
    /// Dieselbe Rechnung wie im Dienst: Kennung und Zeit gehören zusammen. Eine Prüfsumme, keine Unterschrift.
    static func anzeigewert(kennung: String, zeit: Int) -> String {
        let text = ["Nova-Umstellungsanzeige", String(Umstellungshinweis.fassung), kennung, String(zeit)].joined(separator: "\n")
        return Sha256.abdruck(Array(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Kennung und Zeit, wenn der Vermerk vollständig ist und zu dieser App-Fassung passt. Sonst nil.
    var geprueft: (kennung: String, zeit: Int)? {
        guard zustand == "verfallen", fassung == Umstellungshinweis.fassung,
              let kennung, Umstellungshinweis.istKennung(kennung),
              let zeit, zeit > 0, zeit < 1 << 40,
              pruefwert == Self.anzeigewert(kennung: kennung, zeit: zeit) else { return nil }
        return (kennung, zeit)
    }
}

struct Umstellungshinweis: Codable, Equatable {
    static let fassung = 1

    private var stand = Umstellungshinweis.fassung
    private(set) var kennung: String?
    private(set) var zeit: Int?
    private(set) var verstanden = false
    /// Zeit des Koppelns nach der Uhr dieses iPhones. Fehlt bei Kopplungen, die älter sind als diese Fassung.
    private(set) var gekoppelt: Int?
    /// Gilt nur, solange die App läuft, und wird nie gespeichert: Der zuletzt gemeldete Vermerk ist nicht prüfbar.
    private(set) var unklar = false
    /// Der eigene gespeicherte Stand war da, aber nicht lesbar. Wird nie gespeichert; solange die beschädigte Datei
    /// liegt, ergibt jedes Lesen wieder genau das. Ein solcher Stand lässt sich nicht sichern (siehe sichern).
    private(set) var beschaedigt = false

    private enum CodingKeys: String, CodingKey { case stand, kennung, zeit, verstanden, gekoppelt }

    /// Spielraum für abweichende Uhren von iPhone und Nova-Server. Dient nur dem Zusatzsatz, nie dem Ausblenden.
    static let uhrenSpielraum = 300

    init() {}

    /// Stand einer eben bestätigten Kopplung. Ersetzt alles, was unter demselben Namen noch lag.
    init(gekoppelt: Int) { self.gekoppelt = gekoppelt }

    /// Nach der Uhr dieses iPhones lag die gemerkte Umstellung deutlich vor dem Koppeln. Das ist eine Vermutung:
    /// Die Kopplungszeit stammt von der Uhr des iPhones, die Umstellungszeit von der des Nova-Servers, und keine
    /// der beiden ist gegen die andere belegt. Deshalb blendet diese Angabe nie einen Hinweis aus.
    var vorDerKopplung: Bool {
        guard let zeit, let gekoppelt else { return false }
        return zeit <= gekoppelt - Self.uhrenSpielraum
    }

    enum Anzeige: Equatable {
        case keine
        case verfallen(kennung: String, zeit: Int)
        case unklar
    }

    /// Höchstens ein Hinweis. Ein geprüfter, noch nicht bestätigter Vermerk hat Vorrang und steht immer,
    /// unabhängig von der Uhr dieses iPhones.
    var anzeige: Anzeige {
        if let kennung, let zeit, !verstanden { return .verfallen(kennung: kennung, zeit: zeit) }
        return unklar || beschaedigt ? .unklar : .keine
    }

    static func istKennung(_ text: String) -> Bool {
        text.utf8.count == 16 && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static var unlesbar: Self {
        var leer = Self()
        leer.beschaedigt = true
        return leer
    }

    /// Nimmt die Meldung des Dienstes auf. nil: Das Feld fehlte; das ist keine Aussage, der gemerkte Stand bleibt.
    /// Ein beschädigter eigener Stand bleibt beschädigt, bis ein gültiger Vermerk kommt: Ein fehlendes oder
    /// ungültiges Feld klärt nichts. Der gültige Vermerk steht danach unbestätigt da, ohne Kopplungszeit.
    mutating func uebernehmen(_ vermerk: Umstellungsvermerk?) {
        guard let vermerk else { unklar = false; return }
        guard let neu = vermerk.geprueft else { unklar = true; return }
        if beschaedigt {
            self = Self()
            (kennung, zeit) = (neu.kennung, neu.zeit)
            return
        }
        if let kennung, let zeit {
            if neu.kennung == kennung {
                // Dieselbe Kennung mit anderer Zeit ist ein Widerspruch. Der gemerkte Stand bleibt.
                unklar = neu.zeit != zeit
                return
            }
            // Ein älterer Vermerk (etwa aus einer zurückgespielten Ablage) ersetzt den neueren nie.
            guard neu.zeit > zeit else { unklar = false; return }
        }
        (kennung, zeit, verstanden, unklar) = (neu.kennung, neu.zeit, false, false)
    }

    /// Die eine bewusste Bestätigung. Gilt nur für genau den Vermerk, der gerade zu sehen ist.
    mutating func verstehen(_ gezeigt: String) -> Bool {
        guard case .verfallen(let aktuell, _) = anzeige, aktuell == gezeigt else { return false }
        verstanden = true
        return true
    }

    // MARK: Texte

    var titel: String {
        switch anzeige {
        case .keine: return ""
        case .verfallen: return "Frühere Auftragskarten sind verfallen"
        case .unklar: return "Umstellung nicht prüfbar"
        }
    }

    var text: String {
        switch anzeige {
        case .keine: return ""
        case .verfallen(_, let zeit):
            return "Nova wurde am " + Self.zeittext(zeit) + " umgestellt. Auftragskarten, die davor noch offen waren, gelten nicht mehr. "
                + "Ob eine offen war, ist nicht bekannt. Nova sendet beim Wechsel nichts erneut. "
                + "Prüfe frühere Ergebnisse, bevor du den Auftrag noch einmal erteilst."
                + (vorDerKopplung ? " " + Self.vorKopplungSatz : "")
        case .unklar:
            if beschaedigt {
                return "Der auf diesem iPhone gemerkte Stand zu einer Umstellung von Nova ist beschädigt. "
                    + "Ob ein Hinweis offen oder bestätigt war, lässt sich nicht mehr sagen. "
                    + "Verlass dich bitte nicht auf frühere Auftragskarten. Ich übernehme und sende nichts von selbst."
            }
            return "Zu einer Umstellung von Nova liegt ein Vermerk vor, den ich nicht prüfen kann. "
                + "Verlass dich bitte nicht auf frühere Auftragskarten. Ich übernehme und sende nichts von selbst."
        }
    }

    /// Zusatz, wenn die Umstellung nach der Uhr dieses iPhones vor dem Koppeln lag. Eine Vermutung, keine Entwarnung.
    static let vorKopplungSatz = "Nach der Uhr dieses iPhones wurde es erst danach verbunden. "
        + "Stimmt die Uhr, war auf diesem iPhone keine Karte betroffen."

    var fuss: String {
        guard case .verfallen(let kennung, _) = anzeige else { return "" }
        return "Kennung der Umstellung: " + Self.lesbar(kennung)
    }

    static func lesbar(_ kennung: String) -> String {
        let zeichen = Array(kennung.uppercased())
        return stride(from: 0, to: zeichen.count, by: 4).map { String(zeichen[$0..<min($0 + 4, zeichen.count)]) }.joined(separator: "-")
    }

    static func zeittext(_ zeit: Int, zone: TimeZone = .current) -> String {
        let form = DateFormatter()
        form.locale = Locale(identifier: "de_DE")
        form.timeZone = zone
        form.dateFormat = "dd.MM.yyyy 'um' HH:mm 'Uhr'"
        return form.string(from: Date(timeIntervalSince1970: TimeInterval(zeit)))
    }

    // MARK: Ablage auf dem Gerät

    enum Fehler: Error { case ablage }

    private var schluessig: Bool {
        guard stand == Self.fassung, !beschaedigt else { return false }
        if let gekoppelt, gekoppelt <= 0 || gekoppelt >= 1 << 40 { return false }
        if let kennung, let zeit { return Self.istKennung(kennung) && zeit > 0 }
        return kennung == nil && zeit == nil && !verstanden
    }

    /// Reine Namensauflösung. Auch ein schreibgeschützter Ordner muss gelesen werden können.
    /// Vor dem Lesen nie Ordner erzeugen, Backup-Metadaten ändern oder Dateien öffnen.
    static func leseort(_ geraet: String) throws -> URL {
        guard !geraet.isEmpty, geraet.count <= 100, geraet.utf8.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
        }), let basis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { throw Fehler.ablage }
        return basis.appendingPathComponent("Umstellung", isDirectory: true).appendingPathComponent(geraet + ".json")
    }

    /// Nur vor einem tatsächlichen Schreiben: Ordner anlegen und Backup-Ausschluss sicherstellen.
    /// Ist der Ausschluss schon gesetzt, wird keine Metadatenänderung angestoßen.
    private static func ablageVorbereiten(_ datei: URL) throws {
        let fm = FileManager.default
        var ordner = datei.deletingLastPathComponent()
        if !fm.fileExists(atPath: ordner.path) {
            try fm.createDirectory(at: ordner, withIntermediateDirectories: true)
        }
        guard (try fm.attributesOfItem(atPath: ordner.path))[.type] as? FileAttributeType == .typeDirectory
        else { throw Fehler.ablage }
        #if os(iOS)
        if try ordner.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup != true {
            var werte = URLResourceValues()
            werte.isExcludedFromBackup = true
            try ordner.setResourceValues(werte)
            let gepruefterOrdner = URL(fileURLWithPath: ordner.path, isDirectory: true)
            guard try gepruefterOrdner.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
            else { throw Fehler.ablage }
        }
        #endif
    }

    /// Anlegen für ausdrücklich schreibende Aufrufer. Lesende Wege benutzen nur leseort.
    static func datei(_ geraet: String) throws -> URL {
        let ort = try leseort(geraet)
        try ablageVorbereiten(ort)
        return ort
    }

    /// Trennen: entfernt genau die eine Hinweisdatei dieser Kopplung und sonst nichts. Nur eine gewöhnliche kleine
    /// Datei; ein Ordner, ein Verweis oder etwas Größeres unter diesem Namen bleibt unberührt liegen.
    /// Antwort: Liegt danach keine Hinweisdatei dieser Kopplung mehr da?
    @discardableResult
    static func entfernen(_ geraet: String) -> Bool {
        guard let ort = try? leseort(geraet) else { return false }
        let fm = FileManager.default
        guard let merkmale = try? fm.attributesOfItem(atPath: ort.path) else { return !fm.fileExists(atPath: ort.path) }
        guard merkmale[.type] as? FileAttributeType == .typeRegular,
              let groesse = (merkmale[.size] as? NSNumber)?.intValue, groesse <= 2_000 else { return false }
        return (try? fm.removeItem(at: ort)) != nil
    }

    /// Fehlt die Datei, gibt es noch keinen Stand. Ist sie da, aber nicht lesbar, gilt „beschädigt“ (Anzeige
    /// „nicht prüfbar“), nie „nichts gewesen“. Gelesen wird nur; die beschädigte Datei bleibt, wie sie ist.
    static func lesen(_ ort: URL) -> Self {
        // Datei fehlt ist nur dann „noch kein Stand“, wenn das System tatsächlich ENOENT meldet.
        // Keine Entwarnung bei fehlenden Rechten, falschem Dateityp oder sonstigen Lesefehlern.
        let merkmale: [FileAttributeKey: Any]
        do { merkmale = try FileManager.default.attributesOfItem(atPath: ort.path) }
        catch let fehler as NSError {
            if fehler.domain == NSCocoaErrorDomain &&
               [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(fehler.code) { return Self() }
            return .unlesbar
        }
        guard merkmale[.type] as? FileAttributeType == .typeRegular,
              let groesse = (merkmale[.size] as? NSNumber)?.intValue, groesse <= 2_000,
              let daten = try? Data(contentsOf: ort), daten.count <= 2_000,
              let wert = try? JSONDecoder().decode(Self.self, from: daten), wert.schluessig else { return .unlesbar }
        return wert
    }

    /// Ein beschädigter Stand wird nie geschrieben: Sonst läge statt des beschädigten Originals ein leerer,
    /// scheinbar gültiger Stand da, und nach dem nächsten Start hieße es „nichts gewesen“.
    func sichern(_ ort: URL) throws {
        guard schluessig else { throw Fehler.ablage }
        try Self.ablageVorbereiten(ort)
        let daten = try JSONEncoder().encode(self)
        #if os(iOS)
        try daten.write(to: ort, options: [.atomic, .completeFileProtection])
        #else
        try daten.write(to: ort, options: .atomic)
        #endif
        var gelesen = Self.lesen(ort)
        gelesen.unklar = unklar
        guard gelesen == self else { throw Fehler.ablage }
    }
}
