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
