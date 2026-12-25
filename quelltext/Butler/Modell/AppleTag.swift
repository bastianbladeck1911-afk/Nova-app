import Foundation

/// Eine flüchtige Ansicht, keine Kopien in der Tagesmappe. Insbesondere zählt ein
/// Termin nie als abhakbare Aufgabe und eine Erinnerung ohne Datum nie als überfällig.
struct AppleTag {
    struct Zeile: Identifiable, Equatable {
        enum Art: String { case termin, erinnerung }
        let art: Art
        let kennung: String
        let titel: String
        let datum: Date?
        let wann: String
        var id: String { art.rawValue + "-" + kennung }
        var symbol: String { art == .termin ? "calendar" : "bell" }
        var quelle: String { art == .termin ? "Kalender" : "Erinnerungen" }
    }

    var heute: [Zeile] = []
    var eingang: [Zeile] = []
    var spaeter: [Zeile] = []
    var vorschau: [Zeile] = []

    init(termine: [Termin] = [], erinnerungen: [Aufgabe] = [], jetzt: Date, kalender: Calendar = .current) {
        let morgen = kalender.dateInterval(of: .day, for: jetzt)?.end ?? jetzt
        let beginn = kalender.startOfDay(for: jetzt)
        var bekannt = Set<String>()
        let laufend = termine.filter { t in
            t.ende.map { $0 > jetzt } ?? (t.beginn >= jetzt || (t.ganztags && t.beginn >= beginn))
        }
        let events = Uebersicht.ohneDoppelte(laufend.sorted(by: Uebersicht.vor), kalender: kalender)
        let naechster = Tageshilfe.naechsterTermin(events, jetzt: jetzt, kalender: kalender)
            ?? events.first
        for t in events {
            let wann: String
            if t.beginn <= jetzt {
                wann = t.ganztags ? "Ganztägig" : "Jetzt"
            } else {
                wann = Uebersicht.wann(t.beginn, ganztags: t.ganztags, jetzt: jetzt, kalender: kalender)
            }
            let zeile = Zeile(art: .termin, kennung: t.id, titel: t.titel, datum: t.beginn, wann: wann)
            guard bekannt.insert(zeile.id).inserted else { continue }
            if t.beginn < morgen { heute.append(zeile) } else { spaeter.append(zeile) }
            if t.id == naechster?.id { vorschau.append(zeile) }
        }

        var offene: [Zeile] = []
        var mitUhrzeit: Zeile?
        for a in erinnerungen.sorted(by: Self.vor) {
            let wann: String
            if let d = a.faellig, d < beginn {
                wann = "Überfällig"
            } else if let d = a.faellig, a.mitUhrzeit {
                let zeit = Uebersicht.wann(d, ganztags: false, jetzt: jetzt, kalender: kalender)
                wann = d < jetzt ? zeit + " · überfällig" : zeit
            } else {
                wann = Uebersicht.faellig(a.faellig, jetzt: jetzt, kalender: kalender) ?? "Ohne Datum"
            }
            let zeile = Zeile(art: .erinnerung, kennung: a.id, titel: a.titel, datum: a.faellig, wann: wann)
            guard bekannt.insert(zeile.id).inserted else { continue }
            guard let d = a.faellig else { eingang.append(zeile); continue }
            if d < morgen {
                offene.append(zeile)
                if mitUhrzeit == nil && a.mitUhrzeit && d >= jetzt { mitUhrzeit = zeile }
            } else { spaeter.append(zeile) }
        }
        heute += offene
        heute.sort(by: Self.zeitlich)
        spaeter.sort(by: Self.zeitlich)
        // Die nächste Uhrzeit geht auch bei vielen alten Erinnerungen nicht unter.
        if let a = mitUhrzeit ?? offene.first ?? spaeter.first(where: { $0.art == .erinnerung }) {
            vorschau.append(a)
        }
        vorschau.sort(by: Self.zeitlich)
    }

    private static func zeitlich(_ a: Zeile, _ b: Zeile) -> Bool {
        (a.datum ?? .distantFuture, a.titel, a.id) < (b.datum ?? .distantFuture, b.titel, b.id)
    }

    private static func vor(_ a: Aufgabe, _ b: Aufgabe) -> Bool {
        (a.faellig ?? .distantFuture, a.titel, a.id) < (b.faellig ?? .distantFuture, b.titel, b.id)
    }
}
