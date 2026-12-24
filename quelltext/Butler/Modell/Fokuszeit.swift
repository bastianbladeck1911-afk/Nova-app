import Foundation

/// Nur die Endzeit läuft weiter. Bei Pause bleibt die Restzeit ohne Hintergrundarbeit stehen.
struct Fokuszeit: Codable, Equatable {
    let aufgabe: UUID
    var minuten = 5
    var rest: TimeInterval?
    var ende: Date?

    func sekunden(_ jetzt: Date) -> Int {
        let wert = ende?.timeIntervalSince(jetzt) ?? rest ?? Double(minuten) * 60
        return Int(ceil(min(86400, max(0, wert))))
    }

    mutating func umschalten(_ jetzt: Date) {
        if let ende, ende > jetzt {
            rest = ende.timeIntervalSince(jetzt)
            self.ende = nil
        } else {
            ende = jetzt.addingTimeInterval(rest ?? Double(minuten) * 60)
            rest = nil
        }
    }
}

struct Tagesauswahl {
    let heute, spaeter, erledigt: [Tagesaufgabe]
    let anzahlHeute: Int
    let fokus: Tagesaufgabe?

    init(_ plan: Tagesplan, jetzt: Date, kalender: Calendar = .current) {
        let morgen = kalender.dateInterval(of: .day, for: jetzt)?.end ?? jetzt
        let offen = plan.offen
        let aktuell = offen.filter { ($0.faellig ?? .distantPast) < morgen }
        heute = aktuell
        spaeter = offen.filter { ($0.faellig ?? .distantPast) >= morgen }
        erledigt = plan.punkte.filter { $0.abgelegt != true && ($0.fertig ||
            $0.erledigtAm.map { kalender.isDate($0, inSameDayAs: jetzt) } == true) }
        anzahlHeute = erledigt.filter { a in
            a.erledigtAm.map { kalender.isDate($0, inSameDayAs: jetzt) } == true
        }.count
        fokus = offen.first { $0.id == plan.fokus } ?? aktuell.first
    }
}
