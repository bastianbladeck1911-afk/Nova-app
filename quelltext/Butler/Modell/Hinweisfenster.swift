import Foundation

/// Fristen bleiben unverändert. Nur der Zeitpunkt einer lokalen Mitteilung wandert.
struct Hinweisfenster: Equatable {
    var ab = 8
    var bis = 21
    var pauseSeit: Date?
    static let grenze = 32

    func zeiten(_ plan: Tagesplan, jetzt: Date, kalender: Calendar = .current) -> [Date] {
        let morgen = pauseSeit.flatMap { kalender.dateInterval(of: .day, for: $0)?.end }
        let fokusEnde = plan.uhr?.ende
        var zeiten = Set<Date>()
        for aufgabe in plan.punkte where aufgabe.aktiv {
            // Ein ausdrücklich gewähltes „Später“ darf auch eine undatierte Aufgabe zurückholen.
            // Eine erst danach liegende Frist bleibt zusätzlich bestehen.
            var termine = [Date]()
            if let ruhe = aufgabe.ruheBis { termine.append(ruhe) }
            if let frist = aufgabe.faellig, frist > (aufgabe.ruheBis ?? .distantPast) { termine.append(frist) }
            for zeit in termine {
                guard var termin = naechsteZeit(zeit, kalender) else { continue }
                if let seit = pauseSeit, let ende = morgen, termin >= seit && termin < ende {
                    guard let verschoben = naechsteZeit(ende, kalender) else { continue }
                    termin = verschoben
                }
                // Ein abgelaufener Hinweis darf beim erneuten Öffnen nicht nochmals erscheinen.
                // Ein laufender Fokus verschiebt nur Hinweise, die in seine Laufzeit fallen.
                if let ende = fokusEnde, let uhr = plan.uhr, termin < ende,
                   termin >= ende.addingTimeInterval(-Double(uhr.minuten) * 60) {
                    guard let verschoben = naechsteZeit(ende, kalender) else { continue }
                    termin = verschoben
                }
                if termin > jetzt { zeiten.insert(termin) }
            }
        }
        // Gleichzeitig fällige Dinge und nahe Fristen in einer Mitteilung bündeln.
        var auswahl = [Date]()
        for zeit in zeiten.sorted() {
            if let letzte = auswahl.last, zeit.timeIntervalSince(letzte) < 300 { continue }
            auswahl.append(zeit)
            if auswahl.count == Self.grenze { break }
        }
        return auswahl
    }

    private func naechsteZeit(_ datum: Date, _ kalender: Calendar) -> Date? {
        // Erst auf den iOS-Auslösezeitpunkt runden. 20:59:59,5 gehört bei 21 Uhr
        // Ruhebeginn schon in das Zeitfenster des nächsten Morgens.
        let zeit = Date(timeIntervalSince1970: ceil(datum.timeIntervalSince1970))
        let stunde = kalender.component(.hour, from: zeit)
        if (ab..<bis).contains(stunde) { return zeit }
        let tag = stunde < ab ? zeit : kalender.dateInterval(of: .day, for: zeit)?.end
        guard let tag else { return nil }
        return kalender.date(bySettingHour: ab, minute: 0, second: 0, of: tag)
    }
}
