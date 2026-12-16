// Termine und offene Erinnerungen als kurzer Text für eine Frage an Nova (Auftrag 032).
// Nur lesend, nur wenn die Frage danach klingt und die Erlaubnis da ist.
// Dazu (033) die nächsten paar Einträge für den Startbildschirm am Mini-PC.
import Foundation
import EventKit

enum KalenderText {
    static let hoechstens = 3_000          // Zeichen; mit Luft zur Größengrenze der ganzen Nachricht
    private static let tage = "(heute|morgen|übermorgen|woche|wochenende|monat|montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)"
    // Eng gefasst: „Guten Morgen“ oder „heute Licht an“ schicken nichts mit.
    private static let muster: [String] = ["termin", "kalender", "erinner", "aufgabe", "to-?do", #"\bsteht\b.*\ban\b"#,
                                 #"\b(was|wann)\b.*\b"# + tage + #"\b"#,
                                 #"\b(hab|habe|bin)\b.*\b(ich|"# + tage + #")\b.*\b(vor|frei|geplant|"# + tage + #")\b"#]

    static func passtZu(_ frage: String) -> Bool {
        let klein = frage.lowercased()
        return muster.contains { klein.range(of: $0, options: .regularExpression) != nil }
    }

    private struct Eintrag: Encodable {
        let beginn: Int
        let ganztags: Bool
        let titel: String
    }

    private struct Blick: Encodable {
        let stand: Int
        let termine: [Eintrag]
        let erinnerungen: [Eintrag]
    }

    /// Für den Startbildschirm: je höchstens sechs Einträge, Titel höchstens 60 Zeichen. Ohne Auswahl bleibt die jeweilige Liste leer.
    static func tagesblick(jetzt: Date = Date(), leeren: Bool = false) async -> String? {
        let wahl = Privatwahl.aktuell
        var termine: [Termin] = []
        var aufgaben: [Aufgabe] = []
        if !leeren && wahl.anServer && wahl.termineFreigegeben {
            let gelesen = await Task.detached { Leser.termine(ab: jetzt) }.value
            termine = Uebersicht.ohneDoppelte(gelesen, kalender: Calendar.current).sorted { $0.beginn < $1.beginn }
        }
        if !leeren && wahl.anServer && wahl.listenFreigegeben {
            aufgaben = await Leser.aufgaben().sorted { ($0.faellig ?? .distantFuture) < ($1.faellig ?? .distantFuture) }
        }
        guard wahl == Privatwahl.aktuell else { return nil }
        let kurz = { (titel: String) -> String in
            let glatt = String(String.UnicodeScalarView(titel.unicodeScalars.prefix(60)))
            return glatt.isEmpty ? "Ohne Titel" : glatt
        }
        let blick = Blick(
            stand: Int(jetzt.timeIntervalSince1970),
            termine: termine.prefix(6).map { Eintrag(beginn: Int($0.beginn.timeIntervalSince1970), ganztags: $0.ganztags, titel: kurz($0.titel)) },
            erinnerungen: aufgaben.prefix(6).map { Eintrag(beginn: $0.faellig.map { Int($0.timeIntervalSince1970) } ?? 0, ganztags: false, titel: kurz($0.titel)) })
        guard let roh = try? JSONEncoder().encode(blick), roh.count <= 4_000 else { return nil }
        return String(data: roh, encoding: .utf8)
    }

    /// „nil“: keine Erlaubnis, dann geht nichts mit.
    static func holen(jetzt: Date = Date()) async -> String? {
        let wahl = Privatwahl.aktuell
        guard wahl.anServer else { return nil }
        let termineErlaubt = wahl.termineFreigegeben
        let aufgabenErlaubt = wahl.listenFreigegeben
        guard termineErlaubt || aufgabenErlaubt else { return nil }
        let form = DateFormatter()
        form.locale = Locale(identifier: "de_DE")
        form.dateFormat = "EEEE dd.MM. HH:mm"
        var zeilen: [String] = []
        if termineErlaubt {
            let gelesen = await Task.detached { Leser.termine(ab: jetzt) }.value
            let alle = Uebersicht.ohneDoppelte(gelesen, kalender: Calendar.current).sorted { $0.beginn < $1.beginn }
            zeilen.append("Termine der nächsten 7 Tage: \(alle.count)")
            zeilen += alle.prefix(40).map { "Termin \(form.string(from: $0.beginn))\($0.ganztags ? " (ganztägig)" : ""): \($0.titel)" }
        }
        if aufgabenErlaubt {
            let alle = await Leser.aufgaben()
            zeilen.append("Offene Erinnerungen: \(alle.count)")
            let geordnet = alle.sorted { ($0.faellig ?? .distantFuture) < ($1.faellig ?? .distantFuture) }
            zeilen += geordnet.prefix(30).map { eintrag in
                let wann = eintrag.faellig.map { " (fällig \(form.string(from: $0)))" } ?? ""
                return "Erinnerung: \(eintrag.titel)\(wann)"
            }
        }
        guard wahl == Privatwahl.aktuell else { return nil }
        // Zeichen, die beim Verpacken wachsen, ersetzen.
        let text = zeilen.joined(separator: "\n").replacingOccurrences(of: "\"", with: "'").replacingOccurrences(of: "\\", with: " ")
        let kurz = String(String.UnicodeScalarView(text.unicodeScalars.prefix(hoechstens)))
        return text.unicodeScalars.count > hoechstens ? kurz + "\n(gekürzt)" : kurz
    }
}
