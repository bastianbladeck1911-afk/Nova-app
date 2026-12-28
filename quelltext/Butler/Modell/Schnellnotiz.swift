import Foundation

/// Nur Auswahl und Verweise für den offenen Kompass. Die Einträge selbst liegen
/// genau einmal im bestehenden Tagesplan, auch wenn die Sitzung beendet wird.
struct Schnellnotiz {
    var projekt: Tagesprojekt?
    var heute = false
    var termin: Date?
    private(set) var mitschrift: [UUID] = []

    func entwurf(_ text: String, jetzt: Date, kalender: Calendar = .current) -> Tagesaufgabe {
        var a = Tagesaufgabe(titel: text.trimmingCharacters(in: .whitespacesAndNewlines))
        a.projektwahl = projekt
        // Nie ein Datum aus einem inzwischen geänderten Entwurf übernehmen.
        if let termin, termin == Tageshilfe.vorschlag(text, jetzt: jetzt, kalender: kalender) {
            a.faellig = termin
            a.anker = termin
        } else if heute {
            a.geplantAm = jetzt
        }
        return a
    }

    mutating func gesichert(_ id: UUID, sitzung: Bool) {
        heute = false
        termin = nil
        if sitzung {
            if !mitschrift.contains(id) { mitschrift.insert(id, at: 0) }
        } else {
            projekt = nil
        }
    }

    mutating func mitschriftLeeren() { mitschrift.removeAll() }

    func zeilen(_ plan: Tagesplan) -> [Tagesaufgabe] {
        let liste = Dictionary(plan.punkte.map { ($0.id, $0) }, uniquingKeysWith: { _, neu in neu })
        return mitschrift.compactMap { liste[$0] }.filter { $0.abgelegt != true }
    }
}
