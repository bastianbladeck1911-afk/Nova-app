// Vertrag zwischen App und Butler (Auftrag 006). Spiegel von vertrag/nachrichten.py: gleiche Namen, gleiche Werte.
// ENTWURF, ungebaut: Am Mini-PC lässt sich Quelltext für das iPhone nicht übersetzen.
// Ein Test im Baubereich prüft, dass hier jedes Wort des Vertrags vorkommt.
import Foundation

enum Vertrag {
    static let version = 1
    static let hoechstlaenge = 16_000
    static let mitteilung = "Eine Freigabe wartet."
}

enum NachrichtArt: String, Codable {
    case geraetAnmelden = "geraet_anmelden"
    case auftrag = "auftrag"
    case berichtHolen = "bericht_holen"
    case freigabenHolen = "freigaben_holen"
    case freigabeAntwort = "freigabe_antwort"
    case nachVorne = "nach_vorne"
}

enum SchluesselArt: String, Codable {
    case geraet = "geraet"       // gewöhnliche Nachrichten
    case freigabe = "freigabe"   // nur nach Face ID benutzbar; unterschreibt jedes Ja
}

enum GeraeteArt: String, Codable {
    case iphone = "iphone"
    case ipad = "ipad"
    case uhr = "uhr"
}

/// Feste Wörter des Butlers für Annahme und Ablehnung. Nie freier Text.
enum Grund: String, Codable {
    case ok = "ok"
    case formFalsch = "form_falsch"
    case versionFalsch = "version_falsch"
    case codeFalsch = "code_falsch"
    case unbekanntesGeraet = "unbekanntes_geraet"
    case geraetGesperrt = "geraet_gesperrt"
    case zaehlerAlt = "zaehler_alt"
    case unterschriftFalsch = "unterschrift_falsch"
    case geraetDarfNichtFreigeben = "geraet_darf_nicht_freigeben"
    case nurFaceId = "nur_face_id"
    case jaNurInDerApp = "ja_nur_in_der_app"
    case freigabeUnbekannt = "freigabe_unbekannt"
    case abgelaufen = "abgelaufen"
    case schonBeantwortet = "schon_beantwortet"
    case pruefwertPasstNicht = "pruefwert_passt_nicht"
    case einmalwertFalsch = "einmalwert_falsch"
}

// Inhalte der Nachrichten. Die Feldnamen sind die des Vertrags.
struct Leer: Codable {}

struct GeraetAnmelden: Codable {
    let code: String
    let geraet_art: GeraeteArt
    let schluessel_geraet: String
    let schluessel_freigabe: String
}

struct Auftrag: Codable {
    let text: String
    let eingabe: String          // "text" oder "sprache"
}

struct FreigabeAntwort: Codable {
    let nummer: String
    let pruefwert: String
    let entscheidung: String     // "ja" oder "nein"
    let nachweis: String         // "face_id" oder "keiner"
    let quelle: String           // "app" oder "mitteilung"
    let einmalwert: String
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

// Antworten des Butlers. Erst den Kopf lesen, dann bei „ok“ die Daten.
struct AntwortKopf: Decodable {
    let ok: Bool
    let grund: Grund
}

struct AntwortDaten<Daten: Decodable>: Decodable {
    let daten: Daten
}

struct Angemeldet: Decodable {
    let geraet: String
    let darf_freigeben: Bool
}

struct Angenommen: Decodable {
    let angenommen: Bool
}

struct Bericht: Decodable {
    let zeilen: [String]
    let offene_freigaben: Int
}

struct FreigabeEintrag: Decodable, Identifiable {
    let nummer: String
    let was: String
    let pruefwert: String
    let laeuft_ab_in: Int
    let einmalwert: String
    var id: String { nummer }
}

struct Freigaben: Decodable {
    let freigaben: [FreigabeEintrag]
}

struct Entschieden: Decodable {
    let entscheidung: String
}

struct Vorne: Decodable {
    let vorne: Bool
}
