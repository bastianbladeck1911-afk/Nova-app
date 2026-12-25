// Lokaler Rückblick auf Spielgeldstände. Keine Aufträge, Kontozugänge oder Speicherung.
import Foundation

enum Lernlabor {
    enum Profil: Int, CaseIterable {
        case ruhig = 50
        case mutig = 90

        var anteil: Double { Double(rawValue) / 100 }
    }

    enum Regel: String {
        case trend = "Trend"
        case gegenbewegung = "Gegenbewegung"
        case pause = "Pause"
        case stopp = "Verlustbremse"
    }

    struct Messung: Equatable {
        let datum: String
        let wert: Double
    }

    // Der Dienst liefert höchstens 40 ausgewählte Kontostände, keine Einzelkurse.
    // Den Eröffnungsstand vor Tag 1 und den laufenden UTC-Tag nicht verwenden.
    static func messungen(_ labor: StandGesamt.Labor, jetzt: Date) -> [Messung]? {
        let halten = labor.ansaetze.filter { $0.name == "Halten" }
        guard halten.count == 1, let werte = halten.first?.kurve,
              werte.count == labor.punkte.count, werte.count <= 40,
              LaborRechnung.versuchstag(von: labor.von, bis: labor.bis, punkte: labor.punkte) != nil
        else { return nil }

        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "dd.MM.yyyy"
        guard let heute = format.date(from: format.string(from: jetzt)) else { return nil }
        var ergebnis: [Messung] = []
        var zuletzt = Date.distantPast
        for (datum, wert) in zip(labor.punkte, werte).dropFirst() {
            guard let tag = format.date(from: datum), format.string(from: tag) == datum,
                  tag > zuletzt, tag <= heute else { return nil }
            zuletzt = tag
            if tag < heute { ergebnis.append(Messung(datum: datum, wert: wert)) }
        }
        return ergebnis
    }

    struct Konto: Equatable {
        private var bar = 200.0
        private var position = 0.0
        private var hoch = 200.0
        private(set) var kosten = 0.0
        private(set) var rueckgang = 0.0
        private(set) var gestoppt = false
        var stand: Double { bar + position }

        // Der gewünschte Anteil bezieht sich auf den Stand NACH den Modellkosten.
        private mutating func umschichten(_ anteil: Double) {
            let satz = 0.002
            let faktor = anteil * stand >= position ? satz : -satz
            let ziel = anteil * (stand + faktor * position) / (1 + anteil * faktor)
            let wechsel = ziel - position
            let gebuehr = abs(wechsel) * satz
            kosten += gebuehr
            bar -= wechsel + gebuehr
            position = ziel
        }

        // Feste Bremse am ersten Messpunkt ab 15 % Rückgang. Lücken können zu
        // größeren Verlusten führen. Beide Vergleichskonten folgen derselben Regel.
        mutating func schritt(anteil: Double, faktor: Double, bremse: Bool = true) -> Double {
            guard !gestoppt else { return 0 }
            let vorher = stand
            umschichten(anteil)
            position *= faktor
            hoch = max(hoch, stand)
            if bremse && stand <= 0.85 * hoch {
                umschichten(0)
                gestoppt = true
            }
            rueckgang = max(rueckgang, 1 - stand / hoch)
            return stand / vorher - 1
        }
    }

    struct Schritt: Equatable, Identifiable {
        let id: String
        let regel: Regel
        let anteil: Double
        let lernbot: Konto
        let vergleich: Konto
    }

    private struct Lernen {
        var trend = Konto()
        var gegenbewegung = Konto()
        var trendwert = 0.0
        var gegenwert = 0.0

        var regel: Regel {
            if trendwert < 0 && gegenwert < 0 { return .pause }
            return gegenwert > trendwert ? .gegenbewegung : .trend
        }

        // Zwei Schattenkonten beobachten auch die jeweils verworfene Regel.
        // Jüngere Nettorenditen zählen mehr, die Regeln laufen zur Bewertung weiter.
        mutating func auswerten(trendanteil: Double, gegenanteil: Double, faktor: Double) {
            let t = trend.schritt(anteil: trendanteil, faktor: faktor, bremse: false)
            let g = gegenbewegung.schritt(anteil: gegenanteil, faktor: faktor, bremse: false)
            trendwert = 0.8 * trendwert + 0.2 * t
            gegenwert = 0.8 * gegenwert + 0.2 * g
        }
    }

    static func simulieren(_ daten: [Messung], profil: Profil) -> [Schritt] {
        guard (4...40).contains(daten.count),
              daten.allSatisfy({ $0.wert.isFinite && $0.wert > 0 }),
              Set(daten.map(\.datum)).count == daten.count else { return [] }
        var lernen = Lernen()
        var bot = Konto()
        var fest = Konto()
        var geplant = Regel.trend
        var verlauf: [Schritt] = []
        for i in 2..<(daten.count - 1) {
            // Für die Ausführung an i sind nur Bewegung und Lernergebnisse bis i−1
            // bekannt. Die neue Bewegung i → i+1 zählt erst für den Auftrag an i+2.
            let trend = daten[i-1].wert > daten[i-2].wert ? profil.anteil : 0
            let gegen = daten[i-1].wert < daten[i-2].wert ? profil.anteil : 0
            let regel = bot.gestoppt ? .stopp : geplant
            let anteil: Double
            switch regel {
            case .trend: anteil = trend
            case .gegenbewegung: anteil = gegen
            case .pause, .stopp: anteil = 0
            }
            geplant = lernen.regel
            let faktor = daten[i+1].wert / daten[i].wert
            guard faktor.isFinite, faktor > 0 else { return [] }
            _ = bot.schritt(anteil: anteil, faktor: faktor)
            _ = fest.schritt(anteil: profil.anteil, faktor: faktor)
            lernen.auswerten(trendanteil: trend, gegenanteil: gegen, faktor: faktor)
            guard bot.stand.isFinite, fest.stand.isFinite,
                  lernen.trendwert.isFinite, lernen.gegenwert.isFinite else { return [] }
            verlauf.append(Schritt(id: daten[i+1].datum, regel: regel, anteil: anteil,
                                   lernbot: bot, vergleich: fest))
        }
        return verlauf
    }
}
