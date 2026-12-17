// Entwürfe enthalten keine ausführbaren Befehle. Die einzige Wirkung ist
// das bestätigte Merken auf dem Nova-Server.
import Foundation

enum GedankenZiel: Hashable { case ordnen }

struct Gedanke: Codable, Equatable {
    var art, titel, wann, schritt: String
    static let arten = ["Aufgabe", "Termin", "Idee", "Wunsch"]
    static func vergleich(_ text: String) -> String {
        text.folding(options: [.caseInsensitive], locale: Locale(identifier: "de_DE"))
    }
    var kurz: String { wann.isEmpty ? art : "\(art) · \(wann)" }
    var gueltig: Bool {
        Self.arten.contains(art) && !titel.isEmpty && !schritt.isEmpty &&
        titel.unicodeScalars.count <= 80 && wann.unicodeScalars.count <= 45 &&
        schritt.unicodeScalars.count <= 90 &&
        [titel, wann, schritt].allSatisfy {
            $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) &&
            $0.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil
        }
    }
}

struct Gedankenantwort: Decodable {
    var pause: Bool? = nil
    var zustand: String? = nil
    var ab: Int? = nil
    let punkte: [Gedanke]
    let frage, hinweis: String
}

struct WartendeKarte: Decodable, Identifiable {
    let platz: String
    let punkte: [Gedanke]
    var id: String { platz }
}

struct GedankenZeile: Identifiable {
    let id: Int
    let punkt: Gedanke
}

enum Kartenwahl: String { case ja = "karte_ja", spaeter = "karte_spaeter", nein = "karte_nein" }

struct Entwurf: Codable, Equatable {
    var punkte: [Gedanke] = []
    var platz = ""
    var frage = ""
    var ursprung = ""

    var zeilen: [GedankenZeile] {
        punkte.enumerated().map { GedankenZeile(id: $0.offset, punkt: $0.element) }
    }
    var lesetext: String {
        if punkte.isEmpty { return frage }
        let start = punkte.count == 1 ? "Ein Punkt." : "\(punkte.count) Punkte. Schön der Reihe nach."
        let inhalt = punkte.map { $0.titel + ($0.wann.isEmpty ? "" : ", " + $0.wann) }.joined(separator: ". ")
        return "\(start) \(inhalt). \(frage.isEmpty ? "Als Erstes könntest du so anfangen. " + punkte[0].schritt : frage)"
    }
    var kontext: String {
        let liste = punkte.map { "\($0.art) · \($0.titel) · \($0.wann) · \($0.schritt)" }.joined(separator: "\n")
        // Bei einer Rückfrage können noch nicht alle Punkte in der Karte stehen.
        return [frage.isEmpty ? "" : ursprung, liste, frage].filter { !$0.isEmpty }.joined(separator: "\n")
    }
    var gueltig: Bool {
        !punkte.isEmpty && punkte.count <= 8 && punkte.allSatisfy { $0.gueltig } &&
        Set(punkte.map { Gedanke.vergleich($0.titel) }).count == punkte.count
    }
    func problem(_ stand: MeineBasis, wahl: Kartenwahl) -> String? {
        if wahl == .nein { return nil }
        if !frage.isEmpty { return "Beantworte zuerst die kurze Frage." }
        if !gueltig { return "Nutze pro Feld eine Zeile. Titel und erster Schritt dürfen nicht leer sein. Jeder Titel muss verschieden sein." }
        if wahl == .ja {
            let titel = Set(stand.aufgaben.map { Gedanke.vergleich($0.titel) })
            if punkte.contains(where: { titel.contains(Gedanke.vergleich($0.titel)) }) {
                return "Einen Titel gibt es schon in deinen Aufgaben oder im Archiv. Ändere ihn oder lass den Punkt weg."
            }
            if stand.aufgaben.count + punkte.count > 250 { return "Deine Aufgabenliste ist voll." }
        } else if platz.isEmpty && (stand.spaeter ?? []).count >= 12 {
            return "Entscheide zuerst über eine wartende Karte."
        }
        return nil
    }
    func plan(_ stand: MeineBasis, _ wahl: Kartenwahl) -> BasisPlan? {
        guard problem(stand, wahl: wahl) == nil else { return nil }
        var plan = BasisPlan(stand, "Die angezeigte Karte bestätigen", wahl.rawValue, platz)
        if wahl != .nein {
            guard let daten = try? JSONEncoder().encode(punkte),
                  let text = String(data: daten, encoding: .utf8), text.unicodeScalars.count <= 3000 else { return nil }
            plan.wunsch.paket = text
        }
        return plan
    }
    mutating func entferne(_ index: Int) {
        if punkte.indices.contains(index) { punkte.removeSubrange(index...index) }
    }
    static func befehl(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }
}
