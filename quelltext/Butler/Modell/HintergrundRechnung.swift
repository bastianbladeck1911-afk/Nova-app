// Rechenteile für die Seite „Hintergrundaufgaben“ (Auftrag 045). Nur Anzeige: Texte aus festen Wörtern, nichts wird geschaltet.
import Foundation

enum HintergrundRechnung {
    /// Wann die Prüfung zuletzt lief, in Alltagsworten.
    static func letzterLauf(_ eintrag: StandGesamt.Hintergrund.Eintrag) -> String {
        guard let minuten = eintrag.vor_minuten else {
            return eintrag.takt == "läuft dauernd" ? "läuft" : "noch kein Lauf bekannt"
        }
        if minuten < 1 { return "gerade eben" }
        if minuten < 60 { return "vor \(minuten) Min." }
        if minuten < 60 * 24 { return "vor \(minuten / 60) Std." }
        let tage = minuten / (60 * 24)
        return tage == 1 ? "vor 1 Tag" : "vor \(tage) Tagen"
    }

    /// „gruen“, „gelb“, „rot“ in ein Wort; alles andere ist „Unbekannt“.
    static func ergebnis(_ wert: String) -> String {
        switch wert {
        case "gruen": return "In Ordnung"
        case "gelb": return "Achtung"
        case "rot": return "Fehler"
        default: return "Unbekannt"
        }
    }

    /// Name eines Symbols aus der Symbolsammlung des iPhones.
    static func symbol(_ wert: String) -> String {
        switch wert {
        case "gruen": return "checkmark.circle.fill"
        case "gelb": return "exclamationmark.triangle.fill"
        case "rot": return "xmark.octagon.fill"
        default: return "questionmark.circle"
        }
    }

    /// Ob die Prüfung Claude-Kontingent braucht.
    static func kontingent(_ wert: String) -> String {
        switch wert {
        case "ja": return "Braucht Kontingent: ja"
        case "nein": return "Braucht kein Kontingent"
        default: return "Kontingent: noch nicht geklärt"
        }
    }

    /// Eine Zeile für die Übersicht oben: wie viele in Ordnung sind.
    static func zusammenfassung(_ liste: [StandGesamt.Hintergrund.Eintrag]) -> String {
        let gut = liste.filter { $0.ergebnis == "gruen" }.count
        return "\(gut) von \(liste.count) in Ordnung"
    }
}
