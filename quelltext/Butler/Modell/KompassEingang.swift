import Foundation

/// Nur eine Sicht auf bereits gelesene Daten. Keine zweite Liste auf dem Gerät.
/// „Neu“ bezeichnet den noch ungeplanten Eingang, keine geschätzte Lesezeit.
struct KompassEingang {
    enum Auswahl: String, CaseIterable {
        case heute = "Heute", neu = "Neu", offen = "Offen", alle = "Alle"
    }
    enum Ziel {
        case plan(Tagesaufgabe), apple, server
    }
    struct Zeile: Identifiable {
        let id: String
        let titel, quelle, detail, symbol: String
        let datum: Date?
        let heute, neu, termin: Bool
        let ziel: Ziel
        var zusatz = ""
        var fokus = false
        var verknuepft = false

        func passt(_ auswahl: Auswahl) -> Bool {
            switch auswahl {
            case .heute: return heute
            case .neu: return neu
            case .offen: return !termin
            case .alle: return true
            }
        }
    }

    private let zeilen: [Zeile]

    init(plan: Tagesplan, apple: AppleTag, server: [Merkaufgabe], jetzt: Date,
         kalender: Calendar = .current) {
        let tag = Tagesauswahl(plan, jetzt: jetzt, kalender: kalender)
        let heute = Set(tag.heute.map(\.id))
        let eingang = Set(tag.eingang.map(\.id))
        let morgen = kalender.dateInterval(of: .day, for: jetzt)?.end ?? jetzt
        var liste: [Zeile] = []
        var kopien: [String: Int] = [:]
        for a in plan.punkte.reversed() where a.aktiv {
            var details: [String] = []
            if a.projekt != .offen { details.append(a.projekt.rawValue) }
            if a.faellig != nil || (a.ruheBis ?? .distantPast) > jetzt {
                details.append(Tageshilfe.hinweis(a, jetzt: jetzt, kalender: kalender))
            } else {
                details.append(heute.contains(a.id) ? "Für heute" : "Ohne Datum")
            }
            if let quelle = a.quelle, !quelle.isEmpty { kopien[quelle] = liste.count }
            let posten = [a.festposten?.fest, a.festposten?.jahr].compactMap { $0 }
            liste.append(Zeile(id: "plan-" + a.id.uuidString, titel: a.titel,
                               quelle: "Mein Tag", detail: details.joined(separator: " · "),
                               symbol: "checklist", datum: a.faellig, heute: heute.contains(a.id),
                               neu: eingang.contains(a.id), termin: false, ziel: .plan(a),
                               zusatz: ([a.naechster] + posten).joined(separator: " "),
                               fokus: a.id == (plan.uhr?.aufgabe ?? plan.fokus)))
        }
        // Nur eine explizit verknüpfte, weiterhin gleichlautende Plankopie
        // zusammenfassen. Die Bestätigung am Server bleibt eigenständig.
        for a in server where a.offen {
            let entwurf = a.tagesentwurf
            if let index = kopien[a.platz], liste[index].titel == a.titel,
               liste[index].datum == entwurf.faellig, a.status == "offen",
               entwurf.faellig != nil || entwurf.quelltermin == nil {
                liste[index].zusatz += " Nova " + entwurf.naechster
                liste[index].verknuepft = true
                continue
            }
            let wann = entwurf.quelltermin ?? "Ohne Datum"
            liste.append(Zeile(id: "nova-" + a.platz, titel: a.titel,
                               quelle: "Nova", detail: a.status == "wartet" ? "Pausiert · " + wann : wann,
                               symbol: "tray", datum: entwurf.faellig,
                               heute: a.status == "offen" && (entwurf.faellig ?? .distantFuture) < morgen,
                               neu: false, termin: false, ziel: .server, zusatz: entwurf.naechster))
        }
        let heuteApple = Set(apple.heute.map(\.id))
        for a in apple.heute + apple.eingang + apple.spaeter {
            liste.append(Zeile(id: "apple-" + a.id, titel: a.titel, quelle: a.quelle,
                               detail: a.wann, symbol: a.symbol, datum: a.datum,
                               heute: heuteApple.contains(a.id), neu: a.datum == nil,
                               termin: a.art == .termin, ziel: .apple))
        }
        // Stabile Reihenfolge für ungeplante Gedanken, jüngster Einwurf zuerst.
        zeilen = liste.sorted { a, b in
            if a.fokus != b.fokus { return a.fokus }
            return (a.datum ?? .distantFuture) < (b.datum ?? .distantFuture)
        }
    }

    func sichtbar(_ auswahl: Auswahl, suche: String = "") -> [Zeile] {
        let worte = suche.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return zeilen.filter { zeile in
            guard zeile.passt(auswahl) else { return false }
            if worte.isEmpty { return true }
            let text = [zeile.titel, zeile.quelle, zeile.detail, zeile.zusatz].joined(separator: " ")
            return worte.allSatisfy { text.localizedStandardContains($0) }
        }
    }
}
