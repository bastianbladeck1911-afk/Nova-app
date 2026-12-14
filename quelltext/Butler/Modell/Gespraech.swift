// Das Gespräch auf der Startseite (Auftrag 023). Nur Rechenregeln, keine Oberfläche, kein Netz.
// Die Beiträge leben nur im Arbeitsspeicher: Beim Schließen der App sind sie weg (Regel 4 in „Was die App nie tut“).
// Antworten gibt es in diesem Bau nicht. Nova ist noch nicht verbunden, und die Oberfläche sagt das.
import Foundation

struct Beitrag: Identifiable, Equatable {
    let id: Int
    let text: String
}

struct Gespraech: Equatable {
    /// Längster Text, den die Chatzeile annimmt. Längeres wird gekürzt, damit die Anzeige ruhig bleibt.
    static let hoechstlaenge = 4_000

    private(set) var beitraege: [Beitrag] = []

    /// Entfernt Leerraum am Anfang und Ende und kürzt auf die Höchstlänge.
    static func bereinigt(_ roh: String) -> String {
        let knapp = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(knapp.prefix(hoechstlaenge))
    }

    /// Nimmt einen Text ins Gespräch auf. Leeres wird nicht aufgenommen. Antwort: Wurde etwas aufgenommen?
    @discardableResult
    mutating func aufnehmen(_ roh: String) -> Bool {
        let text = Gespraech.bereinigt(roh)
        guard !text.isEmpty else { return false }
        beitraege.append(Beitrag(id: beitraege.count + 1, text: text))
        return true
    }
}

enum Diktat {
    /// Setzt Gesprochenes hinter das, was schon in der Chatzeile stand. Ohne Gesprochenes bleibt die Zeile unverändert.
    static func zusammen(vorher: String, gesprochen: String) -> String {
        let neu = gesprochen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !neu.isEmpty else { return vorher }
        let alt = vorher.trimmingCharacters(in: .whitespacesAndNewlines)
        return alt.isEmpty ? neu : alt + " " + neu
    }
}

enum Tageszeit {
    /// Gruß nach der Stunde (0 bis 23). Ohne Namen: Die Ablage ist öffentlich.
    static func gruss(stunde: Int) -> String {
        switch stunde {
        case 5..<11: return "Guten Morgen."
        case 11..<18: return "Hallo."
        case 18..<23: return "Guten Abend."
        default: return "Noch wach?"
        }
    }
}
