import Foundation

/// Der Tagesüberblick wird auf dem Gerät gebildet. Keine Nachricht an die Gesprächs-KI.
enum Morgenblick {
    static func offen(_ jetzt: Date, _ kalender: Calendar = .current) -> Bool {
        (8..<22).contains(kalender.component(.hour, from: jetzt))
    }

    private static func kurz(_ text: String) -> String {
        let trenner = CharacterSet(charactersIn: ".?!。！？…").union(.controlCharacters).union(.newlines)
        let teile = text.components(separatedBy: trenner).joined(separator: " ").split(whereSeparator: \.isWhitespace)
        let wert = teile.joined(separator: " ")
        return wert.isEmpty ? "Ohne Titel" : String(wert.prefix(54))
    }

    static func text(jetzt: Date, termine: [Termin]?, erinnerungen: [Aufgabe]?,
                     kalender: Calendar = .current) -> String? {
        guard offen(jetzt, kalender), termine != nil || erinnerungen != nil else { return nil }
        let heute = kalender.startOfDay(for: jetzt)
        guard let morgen = kalender.date(byAdding: .day, value: 1, to: heute) else { return nil }
        let uhr = DateFormatter()
        uhr.locale = Locale(identifier: "de_DE")
        uhr.timeZone = kalender.timeZone
        uhr.dateFormat = "HH:mm"
        var saetze: [String] = []
        if let termine {
            let liste = termine.filter { $0.beginn < morgen }.sorted {
                if $0.ganztags != $1.ganztags { return !$0.ganztags }
                return $0.beginn < $1.beginn
            }
            if let erster = liste.first {
                let wann = erster.ganztags ? "Heute" : (erster.beginn < jetzt ? "Gerade" : "Um \(uhr.string(from: erster.beginn)) Uhr")
                let mehr = liste.count > 1 ? " und \(liste.count - 1) weitere" : ""
                saetze.append("\(wann) steht „\(kurz(erster.titel))“ an\(mehr).")
                if liste.count > 1 {
                    let naechster = liste[1]
                    let zeit = naechster.ganztags ? "ganztägig" : uhr.string(from: naechster.beginn) + " Uhr"
                    saetze.append("Außerdem \(zeit) „\(kurz(naechster.titel))“.")
                }
            } else {
                saetze.append("Für heute sehe ich gerade keine weiteren Termine.")
            }
        }
        if let erinnerungen {
            let liste = erinnerungen.filter { ($0.faellig ?? .distantFuture) < morgen }
                .sorted { ($0.faellig ?? .distantFuture) < ($1.faellig ?? .distantFuture) }
            if let erste = liste.first, let datum = erste.faellig {
                let wann = datum < heute || (datum > heute && datum < jetzt) ? "Schon überfällig" :
                    (datum == heute ? "Heute fällig" : "Fällig um \(uhr.string(from: datum)) Uhr")
                let mehr = liste.count > 1 ? " und \(liste.count - 1) weitere" : ""
                saetze.append("\(wann) ist „\(kurz(erste.titel))“\(mehr).")
            } else {
                saetze.append("Ich sehe gerade keine fälligen Erinnerungen.")
            }
        }
        return saetze.joined(separator: " ")
    }
}