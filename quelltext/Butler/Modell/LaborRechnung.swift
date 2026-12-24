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

extension LaborRechnung {
    private static func datumUTC(_ datum: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = TimeZone(secondsFromGMT: 0)!
        f.dateFormat = "dd.MM.yyyy"
        return f.string(from: datum)
    }

    static func heutigerStand(_ labor: StandGesamt.Labor, jetzt: Date) -> Bool {
        labor.bis == datumUTC(jetzt) && labor.berechnet == labor.bis
    }

    // Frische des übertragenen Gesamtstands und des UTC-Tages getrennt prüfen.
    static func aktuellePruefung(_ labor: StandGesamt.Labor, bestaetigt: Bool,
                                 jetzt: Date) -> StandGesamt.Labor.Tagespruefung? {
        guard bestaetigt, heutigerStand(labor, jetzt: jetzt), let p = labor.tagespruefung,
              p.beschlossen > 0 else { return nil }
        let beschlossen = Date(timeIntervalSince1970: Double(p.beschlossen))
        guard beschlossen <= jetzt, datumUTC(beschlossen) == labor.bis,
              p.kursdatum == datumUTC(beschlossen.addingTimeInterval(-86400)),
              p.fuer == datumUTC(beschlossen.addingTimeInterval(86400)),
              p.bots.map(\.name) == ["Trend", "Momentum"] else { return nil }
        guard p.bots.allSatisfy({ b in
            [b.positionen, b.kaeufe, b.verkaeufe, b.gesperrt].allSatisfy { (0...3).contains($0) }
            && b.kaeufe + b.gesperrt <= 3 - b.positionen && b.verkaeufe <= b.positionen
        }) else { return nil }
        return p
    }

    static func laufstatus(_ labor: StandGesamt.Labor, bestaetigt: Bool, jetzt: Date) -> String {
        guard bestaetigt else { return "Verbindung oder Laufstatus gerade unklar" }
        guard heutigerStand(labor, jetzt: jetzt) else { return "Aktueller Tagesstand fehlt" }
        return aktuellePruefung(labor, bestaetigt: bestaetigt, jetzt: jetzt) != nil
            ? "Heute geprüft" : "Tagesstand aktuell · Entscheidung nicht übermittelt"
    }

    static func entscheidung(_ p: StandGesamt.Labor.Tagespruefung, bot: String) -> String? {
        guard let b = p.bots.first(where: { $0.name == bot }) else { return nil }
        if b.kaeufe + b.verkaeufe > 0 { return "Für den nächsten Tagesbeginn sind Spielgeld-Wechsel eingeplant." }
        if b.gesperrt > 0 { return "Keine Wechsel geplant · Wartefrist nach Verkauf aktiv." }
        if b.positionen == 0 { return "Heute geprüft: kein Kaufsignal. Spielgeld bleibt liegen." }
        return "Kein Wechsel geplant. Bestehende Spielgeld-Positionen bleiben bestehen."
    }

    static func laufzeit(_ sekunden: Int) -> String {
        Date(timeIntervalSince1970: Double(sekunden)).formatted(date: .abbreviated, time: .shortened)
    }

    static func naechstePruefung(_ p: StandGesamt.Labor.Tagespruefung, jetzt: Date) -> String? {
        guard let sek = p.naechste_pruefung, Double(sek) > jetzt.timeIntervalSince1970,
              Double(sek) <= jetzt.timeIntervalSince1970 + 86400 else { return nil }
        return laufzeit(sek)
    }
}
