// Vertrag zwischen App und Dienst auf dem Mini-PC (Auftrag 025, Fassung 2).
// Spiegel von bau/dienst025/vertrag/nachrichten.py: gleiche Namen, gleiche Werte. Ein Test dort vergleicht beide.
// Hier steht nur die Form der Nachrichten: keine Adresse, kein Schlüssel, keine Verbindung.
// Die App entscheidet nichts. Was erlaubt ist, prüft allein der Dienst; die App zeigt an und fragt.
import Foundation

enum Vertrag {
    static let version = 2
    static let hoechstlaenge = 60_000
    static let textHoechstens = 12_000
}

enum NachrichtArt: String, Codable {
    case geraetAnmelden = "geraet_anmelden"
    case geraetOeffnen = "geraet_oeffnen"
    case chatSenden = "chat_senden"
    case verlaufHolen = "verlauf_holen"
    case hausHolen = "haus_holen"
    case projekteHolen = "projekte_holen"
    case tagesblickSenden = "tagesblick_senden"
    case pushAnmelden = "push_anmelden"
    case pushAbmelden = "push_abmelden"
    case hausSchalten = "haus_schalten"
    case vorschlagAntwort = "vorschlag_antwort"
    case auftragAntwort = "auftrag_antwort"
    case browserStart = "browser_start"
    case browserBild = "browser_bild"
    case browserTabs = "browser_tabs"
    case browserEingabe = "browser_eingabe"
    case browserEnde = "browser_ende"
    case basisVorlesen = "basis_vorlesen"
    case basisSortieren = "basis_sortieren"
    case basisAnfrage = "basis_anfrage"
    case basisStart = "basis_start"
    case basisPosten = "basis_posten"
    case basisLesen = "basis_lesen"
    case basisEnde = "basis_ende"
    case basisAendern = "basis_aendern"
    case kontenHolen = "konten_holen"
    case kontenPruefen = "konten_pruefen"
    case fragenHolen = "fragen_holen"
    case frageAntwort = "frage_antwort"
}

enum SchluesselArt: String, Codable {
    case geraet = "geraet"       // gewöhnliche Nachrichten
    case freigabe = "freigabe"   // nur nach Face ID benutzbar
}

enum GeraeteArt: String, Codable {
    case iphone = "iphone"
    case ipad = "ipad"
}

/// Feste Wörter des Dienstes für Annahme und Ablehnung. Nie freier Text.
enum Grund: String, Codable, CaseIterable {
    case ok = "ok"
    case formFalsch = "form_falsch"
    case versionFalsch = "version_falsch"
    case codeFalsch = "code_falsch"
    case unbekanntesGeraet = "unbekanntes_geraet"
    case geraetGesperrt = "geraet_gesperrt"
    case wartetAufBestaetigung = "wartet_auf_bestaetigung"
    case zaehlerAlt = "zaehler_alt"
    case unterschriftFalsch = "unterschrift_falsch"
    case nurFaceId = "nur_face_id"
    case zuVieleNachrichten = "zu_viele_nachrichten"
    case nichtErlaubt = "nicht_erlaubt"
    case hausNichtErreichbar = "haus_nicht_erreichbar"
    case vorschlagUnbekannt = "vorschlag_unbekannt"
    case frageUnbekannt = "frage_unbekannt"
    case abgelaufen = "abgelaufen"
    case schonBeantwortet = "schon_beantwortet"
    case pruefwertPasstNicht = "pruefwert_passt_nicht"
    case browserNichtErreichbar = "browser_nicht_erreichbar"
    case stoerung = "stoerung"
}

/// Was sich an einer Kachel tun lässt.
enum Aktion: String, Codable {
    case an = "an"
    case aus = "aus"
    case helligkeit = "helligkeit"
    case ausloesen = "ausloesen"
}

/// Art einer Kachel im Haus.
enum HausArt: String, Codable {
    case licht = "licht"
    case steckdose = "steckdose"
    case szene = "szene"
}

/// Stufe einer Frage: „einfach“ braucht nur einen Tipp, „face_id“ zusätzlich Face ID.
enum Stufe: String, Codable {
    case einfach = "einfach"
    case faceId = "face_id"
}

// MARK: Inhalte der Nachrichten. Die Feldnamen sind die des Vertrags.

struct Leer: Codable {}

struct BasisAnfang: Codable { let anfang: String }
struct BasisSitzung: Codable {
    let sitzung: String
    var ueberblick: String? = nil
}
struct VorleseWunsch: Codable { let sitzung, text: String }

struct SprachAntwort: Codable {
    let status: String
    let ton: Data

    var spielbar: Bool {
        status == "ok" && ton.count > 44 && ton.count <= 9_830_444 &&
        ton.starts(with: "RIFF".utf8) && ton.dropFirst(8).starts(with: "WAVE".utf8)
    }

    var hinweis: String {
        switch status {
        case "reserve": return "Cedar pausiert zum Schutz deines Guthabens. Ich lese mit der iPhone-Stimme weiter."
        case "tag": return "Cedar hat die Tagesgrenze erreicht. Zum Schutz deines Guthabens liest die iPhone-Stimme weiter."
        case "kurz": return "Kurze Pause für Cedar. Die iPhone-Stimme übernimmt."
        case "fehlt": return "Cedar ist noch nicht verbunden. Bis dahin liest die iPhone-Stimme vor."
        case "privat": return "Diesen Text liest die iPhone-Stimme direkt auf deinem Gerät vor."
        default: return "Cedar ist gerade nicht verfügbar. Die iPhone-Stimme übernimmt."
        }
    }
}

struct SortierWunsch: Codable {
    let sitzung, text, bisher: String
    var vorgang: String? = nil
    var modus: String? = nil
}
struct BasisWunsch: Codable {
    let sitzung, beleg, aktion, wahl, titel: String
    var paket: String? = nil
}


struct GeraetAnmelden: Codable {
    let code: String
    let geraet_art: GeraeteArt
    let schluessel_geraet: String      // öffentlicher Teil, 130 Hex-Zeichen
    let schluessel_freigabe: String
    let zusage: String                 // Abdruck des eigenen Zufallswerts; der Wert selbst folgt erst im zweiten Schritt
}

/// Zweiter Schritt des Koppelns: der eigene Zufallswert, auf den sich die App vorher festgelegt hat.
struct GeraetOeffnen: Codable {
    let zufall: String                 // 64 Hex-Zeichen
}

struct ChatSenden: Codable {
    let text: String
    let eingabe: String                // "text" oder "sprache"
    var vorgang: String? = nil
}

/// Nur eine einmalige Rückfrage. Frühere Server kennen diese Form nicht
/// und können deshalb nicht versehentlich ihre gemeinsame Übersicht ersetzen.
struct TagesblickSenden: Codable {
    let probe: String

    init() { probe = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
}

struct TagesblickAblage: Decodable {
    let gespeichert: Bool
    var geleert: Bool?
    var probe: String?
}

/// Fernbedienung des Butler-Browsers (037): ein Tipp, eine Taste, Scrollen oder ein Ziel. Alle Felder sind immer da.
/// „text“ trägt nur das Ziel von „gehe“ und „tab_neu“. Text in ein Feld der Seite gibt es nicht mehr (Runde 3).
struct BrowserEingabe: Codable {
    let was: String
    let x: Int                         // Stelle im Bild in Tausendstel, 0 bis 1000
    let y: Int                         // beim Scrollen: 500 ist Mitte, kleiner = nach oben
    let text: String
    let taste: String                  // "Enter", "Tab", "Backspace", "Escape", "ArrowDown", "ArrowUp" oder ""
}

/// Stand der Anmeldungen im Browser (038): „angemeldet“, „abgemeldet“, „unklar“ oder „unbekannt“ je Seite.
struct Konto: Decodable, Identifiable, Equatable {
    let kennung: String
    let name: String
    let status: String
    let vor_minuten: Int               // -1: noch nicht geprüft
    var id: String { kennung }
}

struct KontenStand: Decodable {
    let konten: [Konto]
    let prueft: Bool
}

struct BrowserBild: Decodable, Equatable {
    let bild: String                   // JPEG als Base64
    let titel: String
    let host: String
    let verhaeltnis: Double            // Breite durch Höhe
}

struct BrowserTab: Decodable, Identifiable, Equatable {
    let nr: Int
    let titel: String
    let host: String
    let vorne: Bool
    var id: Int { nr }
}

struct BrowserTabs: Decodable {
    let tabs: [BrowserTab]
}

struct BrowserGestartet: Decodable {
    let leerlauf: Int
    let hoechstdauer: Int
}

struct VerlaufHolen: Codable {
    let vor: Int                       // 0: die neuesten
    let anzahl: Int
}

struct HausSchalten: Codable {
    let kennung: String
    let aktion: Aktion
    let wert: Int                      // Helligkeit in Prozent, sonst 0
}

struct VorschlagAntwort: Codable {
    let nummer: String
    let pruefwert: String
    let entscheidung: String           // "ja" oder "nein"
}

/// Das Ja (nur mit Face ID) oder Nein zu einer Auftragskarte (042).
struct AuftragAntwort: Codable {
    var fassung: Int? = nil
    let nummer: String
    let pruefwert: String
    let entscheidung: String           // "ja" oder "nein"
}

/// Karte zu einem Auftrag an Zero: was, warum, woran man merkt, dass es fertig ist, dazu die eigenen Worte des Nutzers.
/// Die Zusammenfassung ist nur ein Vorschlag der KI (Daten); es gelten seine eigenen Worte.
struct AuftragKarte: Decodable, Equatable {
    var fassung: Int? = nil
    var bis: Int? = nil
    let nummer: String
    let pruefwert: String
    let laeuft_ab_in: Int
    let was: String
    let warum: String
    let fertig_wenn: String
    let original: String
    let eingefuegt: Bool
}

struct AuftragErgebnis: Decodable {
    let entscheidung: String
    let abgelegt: Bool
    let antwort: Beitrag
}

struct FrageAntwort: Codable {
    let kennung: String
    let pruefwert: String
    let entscheidung: String           // "ja" oder "nein"
}

/// Der Körper einer Nachricht. Er wird als Text gesendet; unterschrieben wird genau dieser Text.
struct Koerper<Inhalt: Codable>: Codable {
    let v: Int
    let art: NachrichtArt
    let geraet: String
    let zaehler: Int
    let schluessel: SchluesselArt
    let inhalt: Inhalt
}

struct Nachricht: Codable {
    let koerper: String
    let unterschrift: String
}

// MARK: Antworten des Dienstes. Erst den Kopf lesen, dann bei „ok“ die Daten.

struct AntwortKopf: Decodable {
    let ok: Bool
    let grund: Grund
}

struct AntwortDaten<Daten: Decodable>: Decodable {
    let daten: Daten
}

struct Angemeldet: Decodable {
    let geraet: String
    let zufall: String                 // Zufallswert des Dienstes, 64 Hex-Zeichen. Das Prüfzeichen rechnet die App selbst.
}

struct Beitrag: Codable, Identifiable, Equatable {
    let nr: Int
    let wer: String                    // "nutzer" oder "nova"
    let text: String
    let zeit: Int
    var vorgang: String? = nil
    var id: Int { nr }
}

struct Vorschlag: Decodable, Equatable {
    let nummer: String
    let text: String                   // vom festen Programm gebaut, nicht von der KI
    let pruefwert: String
    let laeuft_ab_in: Int
}

struct ChatAntwort: Decodable {
    let beitrag: Beitrag
    let antwort: Beitrag
    let vorschlag: Vorschlag?
    let ausgefuehrt: Bool
    let auftrag: AuftragKarte?          // Karte zu einem Auftrag an Zero, wenn Nova einen erkannt hat (042)
}

struct Verlauf: Decodable {
    let beitraege: [Beitrag]
    let mehr: Bool
}

struct Kachel: Decodable, Identifiable, Equatable {
    let kennung: String
    let name: String
    let art: HausArt
    let an: Bool
    let helligkeit: Int?
    let erreichbar: Bool
    var id: String { kennung }
}

struct Raum: Decodable, Identifiable, Equatable {
    let name: String
    let geraete: [Kachel]
    var id: String { name }
}

struct PushAnmelden: Codable {
    let kennung: String                // Zustell-Kennung von Apple, Hex
    let thema: String                  // die Kennung dieser App
}

struct Projekt: Decodable, Identifiable, Equatable {
    let name: String
    let stand: String                  // "läuft", "als Nächstes", "geplant" oder "fertig"
    let kurz: String
    let weiter: String
    var id: String { name }
}

struct Projekte: Decodable {
    let projekte: [Projekt]
    let stand: StandGesamt?            // Gesamtstand für die Seite „Stand“ (042); fehlt, solange der Dienst ihn nicht liefert

    private enum CodingKeys: String, CodingKey { case projekte, stand }

    /// Ein kaputter oder fremd geformter Stand entfernt nur den Stand, nicht die Projektliste.
    init(from decoder: Decoder) throws {
        let behaelter = try decoder.container(keyedBy: CodingKeys.self)
        projekte = try behaelter.decode([Projekt].self, forKey: .projekte)
        stand = try? behaelter.decode(StandGesamt.self, forKey: .stand)
    }
}

/// Der Gesamtstand. Jeder Teil kann fehlen; der Dienst hat alle Texte schon gereinigt.
struct StandGesamt: Decodable, Equatable {
    struct Karten: Decodable, Equatable {
        struct Eintrag: Decodable, Equatable {
            let text: String
            let empfehlung: String?
        }
        let anzahl: Int
        let liste: [Eintrag]
    }
    struct Fragen: Decodable, Equatable {
        let anzahl: Int
        let zeit: String
        let liste: [String]
    }
    struct Auftraege: Decodable, Equatable {
        struct Eintrag: Decodable, Equatable {
            let zeit: String
            let text: String
            let eingefuegt: Bool
        }
        let anzahl: Int
        let liste: [Eintrag]
    }
    struct Gesundheit: Decodable, Equatable {
        let stufe: String              // "ok", "hinweis" oder "unbekannt"
        let zeit: String
        let platte_prozent: Int?
        let auffaellig: [String]
    }
    /// Trading-Lab (Auftrag 041): nur Spielgeld, rückblickend, nur Anzeige. Der Dienst hat Namen und Zahlen streng geprüft;
    /// fehlt das Feld, ist die Berechnung zu alt oder unstimmig, und die App zeigt nichts.
    struct Labor: Decodable, Equatable {
        struct Ansatz: Decodable, Equatable, Identifiable {
            var id: String { name }
            let name: String           // nur Trend, Momentum, Halten, Nichtstun
            let kurve: [Double]        // Stützpunkte des Spielgeld-Kontostands in Euro, gleiche Zahl wie punkte
            let ende: Double
            let rendite: Double        // Prozent, kann negativ sein
            let rueckgang: Double      // größter Rückgang in Prozent
        }
        struct Handel: Decodable, Equatable {
            let datum: String
            let ansatz: String
            let art: String            // "Kauf" oder "Verkauf"
            let waehrung: String
            let betrag: Double
        }
        struct Tagespruefung: Decodable, Equatable {
            struct Bot: Decodable, Equatable {
                let name: String
                let positionen: Int
                let kaeufe: Int
                let verkaeufe: Int
                let gesperrt: Int
            }
            let beschlossen: Int
            let kursdatum: String
            let fuer: String
            let bots: [Bot]
            let naechste_pruefung: Int?
        }
        let berechnet: String
        let von: String
        let bis: String
        let punkte: [String]
        let ansaetze: [Ansatz]
        let trades: [Handel]
        let tagespruefung: Tagespruefung?

        private enum CodingKeys: String, CodingKey {
            case berechnet, von, bis, punkte, ansaetze, trades, tagespruefung
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            berechnet = try c.decode(String.self, forKey: .berechnet)
            von = try c.decode(String.self, forKey: .von)
            bis = try c.decode(String.self, forKey: .bis)
            punkte = try c.decode([String].self, forKey: .punkte)
            ansaetze = try c.decode([Ansatz].self, forKey: .ansaetze)
            trades = try c.decode([Handel].self, forKey: .trades)
            // Eine ältere Gegenstelle oder ein kaputtes optionales Feld lässt die Zahlen sichtbar.
            tagespruefung = try? c.decodeIfPresent(Tagespruefung.self, forKey: .tagespruefung)
        }
    }
    /// Hintergrundaufgaben (Auftrag 045): Name, Takt und „ki“ stehen fest im Dienst; aus der Datei kommen nur Ergebnis und Alter.
    struct Hintergrund: Decodable, Equatable {
        struct Eintrag: Decodable, Equatable, Identifiable {
            var id: String { kennung }
            let kennung: String
            let name: String
            let takt: String
            let ki: String             // "ja", "nein" oder "unklar"
            let ergebnis: String       // "gruen", "gelb" oder "rot"
            let vor_minuten: Int?
        }
        let liste: [Eintrag]
    }
    let aktualisiert: String
    let veraltet: Bool
    let labor: Labor?
    let hintergrund: Hintergrund?
    let karten: Karten?
    let fragen: Fragen?
    let wartet: Int?
    let auftraege: Auftraege?
    let gesundheit: Gesundheit?
}

struct HausMessung: Decodable, Equatable {
    let art, name, raum, wert: String
}

struct HausStand: Decodable {
    let messwerte: [HausMessung]?
    let raeume: [Raum]
    let hinweis: String                // "" oder "sperre_unklar"
    let lampen_ohne_nachfrage: Bool
}

struct Geschaltet: Decodable {
    let geraet: Kachel
}

struct VorschlagErgebnis: Decodable {
    let entscheidung: String
    let ausgefuehrt: Bool
    let antwort: Beitrag
}

struct Frage: Decodable, Identifiable, Equatable {
    let kennung: String
    let text: String
    let empfehlung: String
    let stufe: Stufe
    let pruefwert: String
    let laeuft_ab_in: Int
    var id: String { kennung }
}

struct Abschluss: Decodable, Equatable {
    let nummer: String
    let entscheidung: String
}

/// Feld „umstellung“ in der Antwort auf „fragen_holen“. Unlesbares wird nie zu „kein Vermerk“, sondern zu „unklar“.
struct Umstellungsvermerk: Decodable, Equatable {
    var zustand = ""
    var fassung: Int?
    var kennung: String?
    var zeit: Int?
    var pruefwert: String?

    private enum Feld: String, CodingKey { case zustand, fassung, kennung, zeit, pruefwert }

    init(zustand: String, fassung: Int? = nil, kennung: String? = nil, zeit: Int? = nil, pruefwert: String? = nil) {
        (self.zustand, self.fassung, self.kennung, self.zeit, self.pruefwert) = (zustand, fassung, kennung, zeit, pruefwert)
    }

    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: Feld.self) else { return }
        zustand = (try? c.decode(String.self, forKey: .zustand)) ?? ""
        fassung = try? c.decode(Int.self, forKey: .fassung)
        kennung = try? c.decode(String.self, forKey: .kennung)
        zeit = try? c.decode(Int.self, forKey: .zeit)
        pruefwert = try? c.decode(String.self, forKey: .pruefwert)
    }
}

struct Fragen: Decodable {
    let fragen: [Frage]
    var auftraege: [AuftragKarte]?
    var abschluesse: [Abschluss]?
    /// Dauerhafter Vermerk einer Umstellung. Fehlt das Feld, ist das keine Aussage.
    var umstellung: Umstellungsvermerk?
}

struct Entschieden: Decodable {
    let entscheidung: String
}


extension StandGesamt {
    /// Auch eine lange geöffnete Seite kann inzwischen veraltet sein.
    func frisch(am jetzt: Date) -> Bool {
        guard !veraltet else { return false }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "Europe/Berlin")
        format.dateFormat = "dd.MM.yyyy HH:mm"
        format.isLenient = false
        guard let zeit = format.date(from: aktualisiert), format.string(from: zeit) == aktualisiert else { return false }
        return (-600...7200).contains(jetzt.timeIntervalSince(zeit))
    }

    /// Der Gesamtstand kann neuer sein als die darin genannte Serverprüfung.
    /// Wie beim Erstellen des Berichts gilt höchstens ein Alter von 36 Stunden.
    func ohneBefund(am jetzt: Date) -> Bool {
        guard frisch(am: jetzt), vollstaendig, let gesundheit,
              gesundheit.stufe == "ok", gesundheit.auffaellig.isEmpty,
              let zone = TimeZone(identifier: "Europe/Berlin") else { return false }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = zone
        format.dateFormat = "yyyy dd.MM. HH:mm"
        format.isLenient = false
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = zone
        let jahr = kalender.component(.year, from: jetzt)
        // Die Kurzzeit enthält kein Jahr. Am Jahreswechsel kann der Lauf aus Dezember sein.
        for j in [jahr, jahr - 1] {
            let text = "\(j) " + gesundheit.zeit
            guard let lauf = format.date(from: text), format.string(from: lauf) == text else { continue }
            if (0...129_600).contains(jetzt.timeIntervalSince(lauf)) { return true }
        }
        return false
    }

    var vollstaendig: Bool {
        guard let karten, let fragen, let auftraege, let wartet, let gesundheit else { return false }
        return !fragen.zeit.isEmpty && !gesundheit.zeit.isEmpty &&
            ["ok", "hinweis"].contains(gesundheit.stufe) &&
            karten.anzahl >= karten.liste.count && fragen.anzahl >= fragen.liste.count &&
            auftraege.anzahl >= auftraege.liste.count && wartet >= 0
    }

    var ohneOffeneEintraege: Bool {
        vollstaendig && karten?.anzahl == 0 && fragen?.anzahl == 0 && auftraege?.anzahl == 0 && wartet == 0
    }
}
