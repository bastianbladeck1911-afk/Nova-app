// Das Gespräch auf der Startseite (Auftrag 025). Nur Rechenregeln, keine Oberfläche, kein Netz.
// Der Verlauf liegt beim Dienst auf dem Mini-PC. Die App lädt ihn beim Öffnen und hält ihn nur im Arbeitsspeicher:
// Beim Schließen ist er hier weg und kommt beim nächsten Öffnen wieder vom Mini-PC.
import Foundation

struct Gespraech: Equatable {
    /// Längster Text, den die Chatzeile annimmt (wie im Vertrag). Längeres wird gekürzt.
    static let hoechstlaenge = Vertrag.textHoechstens
    /// So viele Beiträge lädt die App auf einmal.
    static let seite = 30

    private(set) var beitraege: [Beitrag] = []
    /// Gibt es beim Dienst noch ältere Beiträge als die geladenen?
    private(set) var mehrAeltere = false

    /// Entfernt Leerraum am Anfang und Ende und kürzt auf die Höchstlänge. Endet der gekürzte Text auf Leerraum
    /// (der Schnitt fiel hinter ein Wort), wird der auch entfernt.
    static func bereinigt(_ roh: String) -> String {
        let knapp = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(knapp.prefix(hoechstlaenge)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nummer, vor der ältere Beiträge nachgeladen werden. 0: es ist noch nichts geladen.
    var aeltesteNummer: Int { beitraege.first?.nr ?? 0 }

    /// Übernimmt eine geladene Seite. „aeltere“: Die Seite liegt vor dem, was schon da ist.
    mutating func uebernehmen(_ verlauf: Verlauf, aeltere: Bool = false) {
        if aeltere || beitraege.isEmpty {
            mehrAeltere = verlauf.mehr
        }
        aufnehmen(verlauf.beitraege)
    }

    /// Nimmt Beiträge auf: nach Nummer geordnet, jede Nummer nur einmal (der neuere Stand gewinnt).
    mutating func aufnehmen(_ neue: [Beitrag]) {
        var nachNummer: [Int: Beitrag] = [:]
        for beitrag in beitraege + neue {
            nachNummer[beitrag.nr] = beitrag
        }
        beitraege = nachNummer.values.sorted { $0.nr < $1.nr }
    }

    mutating func leeren() {
        beitraege = []
        mehrAeltere = false
    }
}

extension Beitrag {
    var vonNova: Bool { wer == "nova" }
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
