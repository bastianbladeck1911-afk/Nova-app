import Foundation

enum Wiederholung: String, Codable, Identifiable, CaseIterable {
    case nie = "Einmal"
    case taeglich = "Täglich"
    case werktags = "Montag bis Freitag"
    case woche = "Wöchentlich"
    case monat = "Monatlich"
    var id: String { rawValue }

    /// Versäumte Termine werden nicht nachträglich mehrfach ausgeführt.
    func weiter(ab anker: Date, nach jetzt: Date, kalender: Calendar = .current) -> Date? {
        guard self != .nie else { return nil }
        let schwelle = max(anker, jetzt)
        let schritt: Calendar.Component = self == .monat ? .month : self == .woche ? .weekOfYear : .day
        var n = max(1, kalender.dateComponents([schritt], from: anker, to: schwelle).value(for: schritt) ?? 1)
        for _ in 0..<8 {
            guard let tag = kalender.date(byAdding: schritt, value: n, to: anker) else { return nil }
            if tag > schwelle && (self != .werktags || (2...6).contains(kalender.component(.weekday, from: tag))) {
                return tag
            }
            n += 1
        }
        return nil
    }
}

struct Tagesaufgabe: Identifiable, Codable, Equatable {
    var id = UUID()
    var titel = ""
    var naechster = ""
    var faellig: Date?
    var wiederholung = Wiederholung.nie
    var anker: Date?
    var pausiert = false
    var fertig = false
    var erledigtAm: Date?
    var quelle: String?
    var abgelegt: Bool?
    var stand = 0

    var aktiv: Bool { !pausiert && !fertig && abgelegt != true }
    var gueltig: Bool {
        !titel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            titel.count <= 160 && naechster.count <= 240 && (wiederholung == .nie || faellig != nil)
    }

    var winzig: String {
        if !naechster.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return naechster }
        let kurz = titel.lowercased()
        if ["anrufen", "telefonieren", "anruf"].contains(where: kurz.contains) { return "Öffne nur den passenden Kontakt. Der Anruf kann gleich folgen." }
        if ["mail", "antworten", "schreiben"].contains(where: kurz.contains) { return "Schreib zuerst nur den ersten Satz als Entwurf." }
        if ["kaufen", "einkauf", "besorgen"].contains(where: kurz.contains) { return "Notiere zuerst eine Sache, die du brauchst." }
        if ["aufräumen", "putzen", "sortieren"].contains(where: kurz.contains) { return "Nimm dir nur einen Gegenstand vor und lege ihn an seinen Platz." }
        if ["termin", "planen", "buchen"].contains(where: kurz.contains) { return "Suche einen einzigen passenden Zeitpunkt heraus." }
        return "Leg für „\(String(titel.prefix(44)))“ nur das Erste bereit, was du brauchst. Zwei Minuten reichen."
    }

    mutating func verschieben(auf tag: Date) {
        faellig = tag
        anker = tag
        fertig = false
        erledigtAm = nil
    }

    mutating func abschliessen(am jetzt: Date, kalender: Calendar = .current) {
        guard aktiv else { return }
        if wiederholung == .nie { fertig = true; erledigtAm = jetzt; return }
        guard let datum = faellig else { return }
        let start = anker ?? datum
        guard let neu = wiederholung.weiter(ab: start, nach: max(datum, jetzt), kalender: kalender) else { return }
        anker = start
        faellig = neu
        erledigtAm = jetzt
    }
}

/// Gehört ausschließlich zur lokalen Tagesmappe der jeweiligen Kopplung.
struct Parknotiz: Codable, Equatable {
    var schritt = ""
    var frage = ""

    var vollstaendig: Bool {
        [schritt, frage].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

struct Tagesplan: Codable, Equatable {
    var punkte: [Tagesaufgabe] = []
    var fokus: UUID?
    var uhr: Fokuszeit?
    var pause: Sortierpause?

    // Optional, damit Pläne von vor dem Parkplatz lesbar bleiben.
    var parkplatz: [String: Parknotiz]?

    var offen: [Tagesaufgabe] {
        punkte.filter(\.aktiv).sorted { ($0.faellig ?? .distantFuture, $0.titel) < ($1.faellig ?? .distantFuture, $1.titel) }
    }
    var zuletzt: Tagesaufgabe? { punkte.first(where: { $0.id == fokus && $0.aktiv }) ?? offen.first }

    @discardableResult
    mutating func merken(_ aufgabe: Tagesaufgabe) -> Bool {
        guard aufgabe.gueltig else { return false }
        let vorigerAbschluss = punkte.first { $0.id == aufgabe.id }?.erledigtAm
        var a = aufgabe
        a.titel = a.titel.trimmingCharacters(in: .whitespacesAndNewlines)
        a.stand += 1
        if let i = punkte.firstIndex(where: { $0.id == a.id }) {
            guard punkte[i].stand == aufgabe.stand else { return false }
            punkte[i] = a
        } else {
            guard aufgabe.stand == 0, !punkte.contains(where: { a.quelle != nil && a.quelle == $0.quelle }) else { return false }
            punkte.append(a)
        }
        if !a.aktiv || a.erledigtAm != nil && a.erledigtAm != vorigerAbschluss {
            if uhr?.aufgabe == a.id { uhr = nil }
            if fokus == a.id { fokus = nil }
        } else if uhr == nil {
            fokus = a.id
        }
        return true
    }
}

extension Tagesplan {
    // Änderungen an Nutzerdaten und das erste Beanspruchen werden immer gesichert.
    // Eine erneute reine Prüfung desselben belegten Auftrags behält die vorhandene Sicherung.
    func nurPruefung(gegen neu: Self) -> Bool {
        guard let a = pause, let b = neu.pause, a.hatBeleg, b.hatBeleg, a.id == b.id,
              a.text == b.text, a.versuche > 0, a.punkte == b.punkte, a.frage == b.frage,
              [.warten, .wirdGeprueft].contains(a.phase), [.warten, .wirdGeprueft].contains(b.phase)
        else { return false }
        var vergleich = self
        vergleich.pause = b
        return vergleich == neu
    }
}

extension Tagesaufgabe {
    mutating func spaeter(jetzt: Date, kalender: Calendar = .current) {
        guard aktiv, let tag = kalender.date(byAdding: .minute, value: 15, to: max(jetzt, faellig ?? jetzt)) else { return }
        // Nur das nächste Vorkommen verschieben. Die Serie behält ihre Uhrzeit.
        if wiederholung != .nie && anker == nil { anker = faellig }
        faellig = tag
        if wiederholung == .nie { anker = tag }
    }

    mutating func naechsterTag(jetzt: Date, werktag: Bool, kalender: Calendar = .current) {
        guard aktiv else { return }
        let zeit = kalender.dateComponents([.hour, .minute], from: faellig ?? jetzt)
        for n in 1...4 {
            guard let tag = kalender.date(byAdding: .day, value: n, to: jetzt),
                  let datum = kalender.date(bySettingHour: zeit.hour ?? 9, minute: zeit.minute ?? 0,
                                            second: 0, of: tag) else { continue }
            if werktag && !(2...6).contains(kalender.component(.weekday, from: datum)) { continue }
            if wiederholung != .nie && anker == nil { anker = faellig }
            faellig = datum
            if wiederholung == .nie { anker = datum }
            return
        }
    }
}

struct LetzteAenderung {
    let aufgabe: Tagesaufgabe
    let danach: Tagesaufgabe
    let fokus: UUID?

    func zurueck(in plan: Tagesplan) -> Tagesplan? {
        guard plan.punkte.contains(danach), aufgabe.id == danach.id else { return nil }
        var neu = plan
        var alt = aufgabe
        alt.stand = danach.stand
        guard neu.merken(alt) else { return nil }
        neu.fokus = neu.uhr?.aufgabe ?? fokus
        return neu
    }
}
