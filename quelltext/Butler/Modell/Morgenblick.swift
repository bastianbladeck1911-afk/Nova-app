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
            let heuteNoch = termine.filter { termin in
                guard termin.beginn < morgen else { return false }
                if let ende = termin.ende { return ende > jetzt }
                return termin.beginn >= (termin.ganztags ? heute : jetzt)
            }.sorted { ($0.beginn, $0.titel, $0.id) < ($1.beginn, $1.titel, $1.id) }
            let laufend = heuteNoch.filter { !$0.ganztags && $0.beginn <= jetzt }
            let bald = heuteNoch.filter { !$0.ganztags && $0.beginn > jetzt }
            let tag = heuteNoch.filter(\.ganztags)
            // Auch bei mehreren laufenden Terminen bleibt der nächste Start sichtbar.
            let vorn = Array(laufend.prefix(1)) + bald + Array(laufend.dropFirst()) + tag
            for (index, termin) in vorn.prefix(2).enumerated() {
                let name = "„\(kurz(termin.titel))“"
                let rest = index == 1 && vorn.count > 2 ? " (+\(vorn.count - 2) weitere)" : ""
                if termin.ganztags {
                    saetze.append("Heute ganztägig \(name)\(rest).")
                } else if termin.beginn <= jetzt {
                    saetze.append("Gerade läuft \(name)\(rest).")
                } else {
                    let zeit = uhr.string(from: termin.beginn)
                    let gleich = index == 1 && termin.beginn == vorn[0].beginn
                    saetze.append(gleich ? "Zur selben Zeit beginnt \(name)\(rest)." :
                        "Um \(zeit) Uhr beginnt \(name)\(rest).")
                }
            }
            if vorn.isEmpty { saetze.append("Für heute sehe ich keine weiteren Termine.") }
        }
        if let erinnerungen {
            let liste = erinnerungen.filter { ($0.faellig ?? .distantFuture) < morgen }
                .sorted { ($0.faellig ?? .distantFuture, $0.titel) < ($1.faellig ?? .distantFuture, $1.titel) }
            let alt = liste.filter { ($0.faellig ?? .distantFuture) < heute }
            let aktuell = liste.filter { ($0.faellig ?? .distantPast) >= heute }
            let mitUhrzeit = aktuell.first { ($0.faellig ?? heute) > heute }
            if let erste = mitUhrzeit ?? aktuell.first ?? alt.last, let datum = erste.faellig {
                let wann = datum == heute ? "Heute fällig" : datum < jetzt ? "Schon überfällig" :
                    "Um \(uhr.string(from: datum)) Uhr fällig"
                var rest = [String]()
                if aktuell.count > 1 { rest.append("\(aktuell.count - 1) weitere heute") }
                if !aktuell.isEmpty && !alt.isEmpty { rest.append("\(alt.count) von früher") }
                if aktuell.isEmpty && alt.count > 1 { rest.append("\(alt.count - 1) weitere") }
                let zusatz = rest.isEmpty ? "" : " (" + rest.joined(separator: ", ") + ")"
                saetze.append("\(wann) ist „\(kurz(erste.titel))“\(zusatz).")
            } else {
                saetze.append("Ich sehe gerade keine fälligen Erinnerungen.")
            }
        }
        return saetze.joined(separator: " ")
    }
}