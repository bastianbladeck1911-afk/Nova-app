import Foundation

/// Übernimmt nur eindeutige Termine. Alte Freitextangaben bleiben im Editor sichtbar.
extension Merkaufgabe {
    var tagesentwurf: Tagesaufgabe {
        var a = Tagesaufgabe(titel: titel, naechster: gedanke?.schritt ?? "", quelle: platz)
        let tagText = [tag, faellig, gedanke?.wann].compactMap { $0 }.first { !$0.isEmpty }
        let zeit = (uhr ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let tagText {
            a.quelltermin = tagText + (zeit.isEmpty || tagText.contains(":") ? "" : " · " + zeit)
            let text = tagText.replacingOccurrences(of: " um ", with: " ")
                .replacingOccurrences(of: " Uhr", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let absolut = ISO8601DateFormatter().date(from: text) {
                a.faellig = absolut
            } else {
                let format = DateFormatter()
                format.calendar = Calendar(identifier: .gregorian)
                format.locale = Locale(identifier: "en_US_POSIX")
                format.timeZone = TimeZone(identifier: "Europe/Berlin")
                format.isLenient = false
                let zeitangabe = text.contains(":") ? text : text + " " + (zeit.isEmpty ? "09:00" : zeit)
                for muster in ["yyyy-MM-dd HH:mm", "dd.MM.yyyy HH:mm", "d.M.yyyy H:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
                    format.dateFormat = muster
                    if let datum = format.date(from: zeitangabe), format.string(from: datum) == zeitangabe {
                        a.faellig = datum
                        break
                    }
                }
            }
        }
        a.anker = a.faellig
        return a
    }
}

enum Tageshilfe {
    // „Heute“ ohne genaue Uhrzeit erzeugt keine erfundene Frist.
    static func vorschlag(_ text: String, jetzt: Date, kalender: Calendar = .current) -> Date? {
        let s = text.lowercased()
        let regex = try? NSRegularExpression(pattern: #"\b(heute|morgen|übermorgen)\s+(?:um\s+)?([0-9]{1,2})(?::([0-9]{2})(?:\s*uhr)?|\s*uhr)\b"#)
        let treffer = regex?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? []
        guard treffer.count == 1, let m = treffer.first else { return nil }
        func teil(_ n: Int) -> String {
            guard let r = Range(m.range(at: n), in: s) else { return "" }
            return String(s[r])
        }
        let tage = teil(1) == "heute" ? 0 : teil(1) == "morgen" ? 1 : 2
        let minute = Int(teil(3)) ?? 0
        guard let stunde = Int(teil(2)), stunde < 24, minute < 60,
              let tag = kalender.date(byAdding: .day, value: tage, to: jetzt),
              let datum = kalender.date(bySettingHour: stunde, minute: minute, second: 0, of: tag),
              kalender.isDate(tag, inSameDayAs: datum), kalender.component(.hour, from: datum) == stunde,
              datum > jetzt else { return nil }
        return datum
    }

    static func hinweis(_ a: Tagesaufgabe, jetzt: Date, kalender: Calendar = .current) -> String {
        if let bis = a.ruheBis, bis > jetzt {
            return "Zurück im Fokus ab " + zeit(bis)
        }
        guard let datum = a.faellig else { return a.projekt == .offen ? "Ohne Frist" : a.projekt.rawValue }
        if kalender.isDate(datum, inSameDayAs: jetzt) {
            return (datum < jetzt ? "Fällig seit " : "Heute bis ") + zeit(datum)
        }
        let kurz = datum.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
        return (datum < jetzt ? "Offen seit " : "Bis ") + kurz + " · " + zeit(datum)
    }

    static func zeit(_ wert: Date) -> String {
        wert.formatted(.dateTime.hour().minute().locale(Locale(identifier: "de_DE")))
    }

    static func naechsterTermin(_ termine: [Termin], jetzt: Date, kalender: Calendar = .current) -> Termin? {
        let heute = termine.filter {
            ($0.ende.map { $0 > jetzt } ?? ($0.beginn >= jetzt || $0.ganztags)) &&
            (kalender.isDate(jetzt, inSameDayAs: $0.beginn) || ($0.beginn < jetzt && ($0.ende ?? .distantPast) > jetzt))
        }.sorted { $0.beginn < $1.beginn }
        return heute.first { !$0.ganztags && $0.beginn > jetzt }
            ?? heute.first { !$0.ganztags } ?? heute.first
    }
}
