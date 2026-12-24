// Der geschützte Bereich hält nur eine Ansicht im Arbeitsspeicher.
// In der App gibt es keine dauerhafte Kopie des Tresors.
import Foundation

enum MeineSeite: String, Identifiable, Hashable, CaseIterable {
    case aufgaben, konten, ki, schutz
    var id: String { rawValue }
    var titel: String {
        switch self {
        case .aufgaben: return "Meine Aufgaben"
        case .konten: return "Konten"
        case .ki: return "KI"
        case .schutz: return "Schutz und Sicherung"
        }
    }
    var bild: String {
        switch self {
        case .aufgaben: return "checklist"
        case .konten: return "person.crop.circle"
        case .ki: return "text.bubble"
        case .schutz: return "checkmark.shield"
        }
    }
}

struct Sprachkosten: Decodable {
    let tag, monat, maxTag, maxMonat: Int

    static func dollar(_ wert: Int) -> String {
        let betrag = Double(wert) / 1_000_000
        return betrag.formatted(.number.locale(Locale(identifier: "de_DE")).precision(.fractionLength(2...6))) + " USD"
    }
}

struct Tagesverbrauch: Decodable {
    let karten, cedar, pausen: Int
}

struct MeineBasis: Decodable {
    let sitzung, beleg: String
    let konten: [ProbeKonto]
    let andere: [AnderesGeraet]
    var aufgaben: [Merkaufgabe]
    var aufgabenVersion: Int? = nil
    var folgeAufgaben: Int? = nil
    let anbieter, ruhe, hinweis: String
    let verbrauch, grenze, kosten: Int
    let sicherung, still: Bool
    let eingeschraenkt: Bool?
    var hausFest: Bool? = nil
    var fortsetzen: Bool? = nil
    var heute: Tagesverbrauch? = nil
    var stimme: Sprachkosten? = nil
    var luecke: Bool? = nil
    var zeitwahl: [String: Bool]? = nil
    var spaeter: [WartendeKarte]? = nil

    var rest: Int { max(0, grenze - verbrauch) }
    var kannZaehlen: Bool { ["kurz", "satz"].contains(anbieter) && rest > 0 && kosten == 0 }
    var anzeige: String {
        switch anbieter {
        case "kurz": return "Kurzantwort"
        case "satz": return "Ganzer Satz"
        default: return "Aus"
        }
    }
    var offene: Int { aufgaben.filter { $0.status == "offen" || $0.status == "wartet" }.count }
    func aufSeite(_ seite: MeineSeite) -> String {
        switch seite {
        case .aufgaben: return "\(offene) offen"
        case .konten: return "\(konten.filter { $0.verbunden }.count) Testkonten"
        case .ki: return anzeige
        case .schutz: return "0 €"
        }
    }
}

struct ProbeKonto: Decodable, Identifiable {
    let name, titel: String
    let verbunden, lesen: Bool
    var id: String { name }
    var stand: String {
        if !verbunden { return "Getrennt" }
        return lesen ? "Nur lesen" : "Lesen pausiert"
    }
}

struct AnderesGeraet: Decodable, Identifiable {
    let platz, name: String
    var id: String { platz }
}

struct Merkaufgabe: Decodable, Identifiable {
    let platz, titel, status, ergebnis, quelle, anbieter: String
    var gedanke: Gedanke? = nil
    var faellig: String? = nil
    var fassung: String? = nil
    var tag: String? = nil
    var uhr: String? = nil
    var id: String { platz }
    var offen: Bool { status == "offen" || status == "wartet" }
    var stand: String {
        switch status {
        case "offen": return "Offen"
        case "wartet": return "Pausiert. Du kannst später erneut bestätigen."
        case "fertig": return ergebnis.isEmpty ? "Erledigt" : ergebnis
        case "archiv": return "Im Archiv"
        default: return "Wird geprüft"
        }
    }
}

struct BasisPlan {
    let frage: String
    var wunsch: BasisWunsch
    init(_ basis: MeineBasis, _ frage: String, _ aktion: String, _ wahl: String = "", titel: String = "") {
        self.frage = frage
        self.wunsch = BasisWunsch(sitzung: basis.sitzung, beleg: basis.beleg, aktion: aktion, wahl: wahl, titel: titel)
    }
}
