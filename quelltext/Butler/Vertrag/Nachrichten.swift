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
    case hausSchalten = "haus_schalten"
    case vorschlagAntwort = "vorschlag_antwort"
    case auftragAntwort = "auftrag_antwort"
    case browserStart = "browser_start"
    case browserBild = "browser_bild"
    case browserTabs = "browser_tabs"
    case browserEingabe = "browser_eingabe"
    case browserAnmelden = "browser_anmelden"
    case browserEnde = "browser_ende"
    case basisVorlesen = "basis_vorlesen"
    case basisSortieren = "basis_sortieren"
    case basisAnfrage = "basis_anfrage"
    case basisStart = "basis_start"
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
    var daten: String? = nil           // Termine und Erinnerungen, nur wenn danach gefragt wird (032)
    var vorgang: String? = nil
}

struct TagesblickSenden: Codable {
    let daten: String                  // die nächsten Termine und Erinnerungen als JSON-Text (033)
}

struct TagesblickAblage: Decodable {
    let gespeichert: Bool
}

/// Fernbedienung des Butler-Browsers (037): ein Tipp, Text, eine Taste oder Scrollen. Alle Felder sind immer da.
struct BrowserEingabe: Codable {
    let was: String                    // "klick", "text", "taste", "scroll", "gehe", "tab_neu" (Adresse in text), "tab_vor" oder "tab_zu" (Nummer in x), "anmelden_start" (Name der Seite in text)
    let x: Int                         // Stelle im Bild in Tausendstel, 0 bis 1000
    let y: Int                         // beim Scrollen: 500 ist Mitte, kleiner = nach oben
    let text: String                   // nur bei "text", sonst ""
    let taste: String                  // "Enter", "Tab", "Backspace", "Escape", "ArrowDown", "ArrowUp" oder ""
}

/// Zugangsdaten aus der Passwörter-App des iPhones (Face ID). Der Dienst trägt sie ein und vergisst sie sofort.
struct BrowserAnmelden: Codable {
    let benutzer: String
    let kennwort: String
}

/// Antwort auf „anmelden_start“: der Rechnername, auf dem der Dienst später die Zugangsdaten einträgt.
struct BrowserZiel: Decodable {
    let host: String
}

/// Antwort auf „browser_anmelden“: ob eingetragen wurde, sonst warum nicht („kein_feld“, „kein_kennwortfeld“, „falsche_seite“).
struct BrowserAnmeldeErgebnis: Decodable {
    let eingetragen: Bool
    let warum: String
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
    let nummer: String
    let pruefwert: String
    let entscheidung: String           // "ja" oder "nein"
}

/// Karte zu einem Auftrag an Zero: was, warum, woran man merkt, dass es fertig ist, dazu die eigenen Worte des Nutzers.
/// Die Zusammenfassung ist nur ein Vorschlag der KI (Daten); es gelten seine eigenen Worte.
struct AuftragKarte: Decodable, Equatable {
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
        let stufe: String              // "gut", "hinweis" oder "warnung"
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
        let berechnet: String
        let von: String
        let bis: String
        let punkte: [String]
        let ansaetze: [Ansatz]
        let trades: [Handel]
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

struct Fragen: Decodable {
    let fragen: [Frage]
}

struct Entschieden: Decodable {
    let entscheidung: String
}
