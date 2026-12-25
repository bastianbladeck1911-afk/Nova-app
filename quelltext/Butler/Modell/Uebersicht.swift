// Rechenregeln für das Dashboard (Auftrag 023): Termine und Erinnerungen ordnen, kürzen und beschriften.
// Hier wird nichts gelesen und nichts geschrieben. Die Daten liefert Geraet/Leser.swift, nur lesend.
import Foundation

struct Termin: Identifiable, Equatable {
    let id: String
    let titel: String
    let beginn: Date
    let ganztags: Bool
    var ende: Date? = nil
}

struct Aufgabe: Identifiable, Equatable {
    let id: String
    let titel: String
    let faellig: Date?
    // Eine echte Uhrzeit um 00 Uhr unterscheidet sich von einem reinen Datum.
    var mitUhrzeit: Bool = false
}

enum Uebersicht {
    /// So viele Zeilen zeigt eine Kachel höchstens. Der Rest steht als „und … weitere“ darunter.
    static let zeilen = 5
    /// So viele Tage schaut der Kalender voraus.
    static let tage = 7

    static func titel(_ roh: String?) -> String {
        let knapp = (roh ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return knapp.isEmpty ? "Ohne Titel" : knapp
    }

    /// Fasst doppelte ganztägige Einträge zusammen: gleicher Titel am gleichen Tag steht nur einmal da.
    /// So erscheint ein Geburtstag, der in zwei Kalendern steht (zum Beispiel aus den Kontakten und selbst
    /// eingetragen), nur einmal. Termine mit Uhrzeit bleiben unberührt. Die Reihenfolge bleibt erhalten.
    static func ohneDoppelte(_ termine: [Termin], kalender: Calendar) -> [Termin] {
        var gesehen: [(tag: Date, titel: String, teile: Set<String>, geburtstag: Bool)] = []
        return termine.filter { termin in
            guard termin.ganztags else { return true }
            let tag = kalender.startOfDay(for: termin.beginn)
            let titel = termin.titel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let teile = namensTeile(titel)
            let geburtstag = titel.contains("geburtstag") || titel.contains("birthday")
            let doppelt = gesehen.contains { alt in
                guard alt.tag == tag else { return false }
                if alt.titel == titel { return true }
                // Geburtstag aus zwei Kalendern mit verschiedenem Wortlaut: derselbe Name steckt in beiden.
                return (geburtstag || alt.geburtstag) && !teile.isEmpty && !alt.teile.isEmpty
                    && (teile.isSubset(of: alt.teile) || alt.teile.isSubset(of: teile))
            }
            if !doppelt { gesehen.append((tag, titel, teile, geburtstag)) }
            return !doppelt
        }
    }

    /// Die Wörter eines Titels, die zum Namen gehören (ohne „Geburtstag“, Zahlen, Zeichen und das Genitiv-s).
    static func namensTeile(_ titel: String) -> Set<String> {
        let fuellwoerter: Set<String> = ["geburtstag", "birthday", "hat", "von", "vom", "am", "feiert", "der", "die", "s"]
        let woerter = titel.lowercased().split { !$0.isLetter }.map { String($0) }
        return Set(woerter.filter { !fuellwoerter.contains($0) }.map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 })
    }

    /// Die eine Reihenfolge für Termine: nach Beginn, bei gleichem Beginn nach Titel, dann nach Kennung.
    /// Liste und Markierung „gleich dran“ benutzen dieselbe, damit sie nie verschiedene Termine meinen.
    static func vor(_ a: Termin, _ b: Termin) -> Bool {
        (a.beginn, a.titel, a.id) < (b.beginn, b.titel, b.id)
    }

    /// Die nächsten Termine, frühester zuerst.
    static func naechste(_ termine: [Termin]) -> [Termin] {
        Array(termine.sorted(by: vor).prefix(zeilen))
    }

    /// Offene Erinnerungen: erst die mit Datum (frühestes zuerst), dann die ohne, nach Titel.
    static func offene(_ aufgaben: [Aufgabe]) -> [Aufgabe] {
        let geordnet = aufgaben.sorted { a, b in
            switch (a.faellig, b.faellig) {
            case let (x?, y?): return (x, a.titel) < (y, b.titel)
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return a.titel.localizedCaseInsensitiveCompare(b.titel) == .orderedAscending
            }
        }
        return Array(geordnet.prefix(zeilen))
    }

    /// Satz für das, was nicht mehr in die Kachel passt. Ohne Rest: nichts.
    static func rest(gesamt: Int) -> String? {
        let uebrig = gesamt - zeilen
        guard uebrig > 0 else { return nil }
        return uebrig == 1 ? "und 1 weiterer Eintrag" : "und \(uebrig) weitere Einträge"
    }

    /// Der Termin, der als Nächstes beginnt („gleich dran“). Laufende und ganztägige zählen nicht.
    /// Beginnen zwei gleichzeitig, ist es der, der auch in der Liste zuerst steht.
    static func gleichDran(_ termine: [Termin], jetzt: Date) -> String? {
        termine.filter { !$0.ganztags && $0.beginn > jetzt }.min(by: vor)?.id
    }

    /// „Heute, 14:00“, „Morgen, ganztägig“, „Mi., 16. Dez., 09:30“.
    static func wann(_ tag: Date, ganztags: Bool, jetzt: Date, kalender: Calendar) -> String {
        let uhr = DateFormatter()
        uhr.calendar = kalender
        uhr.timeZone = kalender.timeZone
        uhr.locale = Locale(identifier: "de_DE")
        uhr.dateFormat = "HH:mm"
        let zeit = ganztags ? "ganztägig" : uhr.string(from: tag)

        let heute = kalender.startOfDay(for: jetzt)
        let abstand = kalender.dateComponents([.day], from: heute, to: kalender.startOfDay(for: tag)).day ?? 0
        switch abstand {
        case 0: return "Heute, \(zeit)"
        case 1: return "Morgen, \(zeit)"
        default:
            uhr.setLocalizedDateFormatFromTemplate("EEEdMMM")
            return "\(uhr.string(from: tag)), \(zeit)"
        }
    }

    /// Fälligkeit einer Erinnerung, kurz. Ohne Datum: nichts.
    static func faellig(_ tag: Date?, jetzt: Date, kalender: Calendar) -> String? {
        guard let tag else { return nil }
        let heute = kalender.startOfDay(for: jetzt)
        let abstand = kalender.dateComponents([.day], from: heute, to: kalender.startOfDay(for: tag)).day ?? 0
        switch abstand {
        case ..<0: return "Überfällig"
        case 0: return "Heute"
        case 1: return "Morgen"
        default:
            let datum = DateFormatter()
            datum.calendar = kalender
            datum.timeZone = kalender.timeZone
            datum.locale = Locale(identifier: "de_DE")
            datum.setLocalizedDateFormatFromTemplate("EEEdMMM")
            return datum.string(from: tag)
        }
    }

    /// Wortlaut für eine Anzahl. Einzahl und Mehrzahl getrennt, damit nie „1 Fotos“ dasteht.
    static func anzahl(_ zahl: Int, eins: String, viele: String) -> String {
        zahl == 1 ? "1 \(eins)" : "\(zahl.formatted(.number.locale(Locale(identifier: "de_DE")))) \(viele)"
    }
}
