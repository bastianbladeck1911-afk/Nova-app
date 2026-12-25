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
    static let maximum = 3
    let heute, eingang, spaeter, erledigt: [Tagesaufgabe]
    let prioritaeten: [Tagesaufgabe]
    let anzahlHeute: Int
    let fokus: Tagesaufgabe?

    init(_ plan: Tagesplan, jetzt: Date, kalender: Calendar = .current) {
        let morgen = kalender.dateInterval(of: .day, for: jetzt)?.end ?? jetzt
        let gewaehlt = plan.uhr?.aufgabe ?? plan.fokus
        var aktiv: [Tagesaufgabe] = []
        var ruhe: [Tagesaufgabe] = []
        var ungeplant: [Tagesaufgabe] = []
        var spaeterGeplant: [Tagesaufgabe] = []

        // Nur bewusst ausgewählte oder terminierte Aufgaben zählen zum Tag.
        // Ein neuer Gedanke verdrängt den aktuellen Fokus nicht.
        for a in plan.offen {
            if a.id == gewaehlt {
                aktiv.insert(a, at: 0)
            } else if let zeit = a.faellig ?? a.ruheBis {
                if zeit >= morgen && (a.ruheBis ?? .distantFuture) >= morgen {
                    spaeterGeplant.append(a)
                } else if let bis = a.ruheBis, bis > jetzt {
                    ruhe.append(a)
                } else {
                    aktiv.append(a)
                }
            } else if let am = a.geplantAm, kalender.isDate(am, inSameDayAs: jetzt) {
                aktiv.append(a)
            } else {
                ungeplant.append(a)
            }
        }

        // Eine große Zahl alter Aufgaben darf die nächste Frist nicht aus der Kurzliste drängen.
        // Ein bewusst gewählter Fokus bleibt dabei immer an erster Stelle.
        if let index = aktiv.firstIndex(where: { a in
            guard let datum = a.faellig else { return false }
            return datum >= jetzt && datum < morgen
        }), index >= Self.maximum {
            let dringend = aktiv.remove(at: index)
            let platz = aktiv.first?.id == gewaehlt ? 1 : 0
            aktiv.insert(dringend, at: platz)
        }

        // Aufgeschobene Punkte bleiben mitsamt ihrer ursprünglichen Frist sichtbar.
        heute = aktiv + ruhe
        eingang = ungeplant
        spaeter = spaeterGeplant
        prioritaeten = Array(aktiv.prefix(Self.maximum))
        fokus = aktiv.first
        erledigt = plan.punkte.filter { $0.abgelegt != true && ($0.fertig ||
            $0.erledigtAm.map { kalender.isDate($0, inSameDayAs: jetzt) } == true) }
        anzahlHeute = erledigt.filter { a in
            a.erledigtAm.map { kalender.isDate($0, inSameDayAs: jetzt) } == true
        }.count
    }
}
