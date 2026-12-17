// Rechenteile für die Seite „Trading-Lab“ (Auftrag 041). Nur Anzeige, nur Spielgeld: keine Bewertung, keine Rangfolge, keine Farbe.
import Foundation

enum LaborRechnung {
    /// Dieser Satz steht fest im Code und nie in einer Datei, die der Dienst liefert.
    static let hinweis = "Nur Spielgeld, rückblickend, kein Rat, kein Beweis"

    struct Balken: Identifiable, Equatable {
        let id: Int
        let hoehe: Double          // 0 bis 1, bezogen auf die Kurve selbst (nicht vergleichbar zwischen Kurven)
    }

    /// Je Stützpunkt ein Balken von 0 (tiefster Punkt der Kurve) bis 1 (höchster). Gleichbleibende Kurve: überall 0,5.
    static func balken(_ kurve: [Double]) -> [Balken] {
        guard let tief = kurve.min(), let hoch = kurve.max() else { return [] }
        return kurve.enumerated().map { Balken(id: $0.offset, hoehe: hoch > tief ? ($0.element - tief) / (hoch - tief) : 0.5) }
    }

    /// Die Reihenfolge ist die des Dienstes (fest). Es wird nie nach Ergebnis sortiert.
    static func reihenfolge(_ ansaetze: [StandGesamt.Labor.Ansatz]) -> [StandGesamt.Labor.Ansatz] { ansaetze }

    static func zahl(_ wert: Double) -> String {
        String(format: "%.2f", wert).replacingOccurrences(of: ".", with: ",")
    }

    static func euro(_ wert: Double) -> String { zahl(wert) + " €" }

    static func prozent(_ wert: Double) -> String { zahl(wert) + " %" }
}

extension LaborRechnung {
    // Der erste Punkt ist nur die Eröffnungsreserve am Vorabend.
    static func versuchstag(von: String, bis: String, punkte: [String]) -> Int? {
        guard von == "16.12.2026", punkte.count >= 2, punkte.first == von,
              punkte[1] == "17.12.2026", punkte.last == bis else { return nil }
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = TimeZone(secondsFromGMT: 0)!
        let f = DateFormatter()
        f.calendar = kalender
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = kalender.timeZone
        f.dateFormat = "dd.MM.yyyy"
        guard let beginn = f.date(from: punkte[1]), let ende = f.date(from: bis), ende >= beginn,
              f.string(from: ende) == bis,
              let tage = kalender.dateComponents([.day], from: beginn, to: ende).day else { return nil }
        return tage + 1
    }

    static func zeitreihe(tag: Int, anzahl: Int) -> String? {
        // Der Dienst überträgt höchstens 40 Punkte inklusive des Vorabends.
        if tag <= anzahl - 1 { return nil }
        if anzahl < 40 { return "Es fehlen Tageswerte. Die Bots holen verpasste Käufe und Verkäufe nicht nach." }
        return "Die Kurve zeigt ausgewählte Tage. Ob Tage fehlen, prüft Nova auf dem Server."
    }

    static func gelernt(_ name: String) -> String? {
        switch name {
        case "Trend": return "Trend wartet jetzt auf einen klaren Abstand zum Durchschnitt, weil häufiges Wechseln teuer war."
        case "Momentum": return "Bei Momentum fraßen die Gebühren den Gewinn auf, deshalb muss der Kurs über einen und über drei Monate gestiegen sein."
        default: return nil
        }
    }

    static func unterschied(_ stand: Double) -> String {
        let cent = Int(((stand - 200) * 100).rounded())
        guard cent != 0 else { return "Unverändert seit Tag 1" }
        return (cent > 0 ? "+" : "−") + euro(Double(abs(cent)) / 100) + " seit Tag 1"
    }
}
