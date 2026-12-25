// Rechenregeln für die Haussteuerung (Auftrag 025). Keine Oberfläche, kein Netz.
// Die App entscheidet nicht, was geschaltet werden darf: Sie zeigt nur, was der Dienst ihr als Kachel gibt, und
// schickt bei einem Tipp einen Wunsch. Ob er gilt, prüft der Dienst gegen seine Erlaubt-Liste.
import Foundation

/// Was ein Tipp auf eine Kachel wünscht.
struct Schaltwunsch: Equatable {
    let aktion: Aktion
    let wert: Int
}

enum HausRegeln {
    /// Ein Tipp schaltet um: an wird aus, aus wird an, eine Szene startet. Nicht Erreichbares lässt sich nicht tippen.
    static func tipp(_ kachel: Kachel) -> Schaltwunsch? {
        guard kachel.erreichbar else { return nil }
        switch kachel.art {
        case .szene: return Schaltwunsch(aktion: .ausloesen, wert: 0)
        case .steckdose: return nil
        case .licht: return Schaltwunsch(aktion: kachel.an ? .aus : .an, wert: 0)
        }
    }

    /// Wunsch für eine Helligkeit in Prozent. Nur Lampen lassen sich dimmen; 0 heißt aus.
    static func helligkeit(_ kachel: Kachel, prozent: Int) -> Schaltwunsch? {
        guard kachel.erreichbar, kachel.art == .licht else { return nil }
        return Schaltwunsch(aktion: .helligkeit, wert: min(100, max(0, prozent)))
    }

    /// Die zweite Zeile der Kachel: der Zustand in einem Wort.
    static func zustand(_ kachel: Kachel) -> String {
        guard kachel.erreichbar else { return "Nicht erreichbar" }
        switch kachel.art {
        case .szene: return "Szene"
        case .steckdose: return kachel.an ? "An" : "Aus"
        case .licht:
            guard kachel.an else { return "Aus" }
            if let hell = kachel.helligkeit { return "\(hell) %" }
            return "An"
        }
    }

    /// Name eines Symbols aus der Symbolsammlung des iPhones.
    static func symbol(_ kachel: Kachel) -> String {
        switch kachel.art {
        case .szene: return "sparkles"
        case .steckdose: return kachel.an ? "powerplug.fill" : "powerplug"
        case .licht: return kachel.an ? "lightbulb.fill" : "lightbulb"
        }
    }

    /// Vorlese-Text einer Kachel: Name, Zustand und was ein Tipp tut.
    static func vorlesen(_ kachel: Kachel) -> String {
        "\(kachel.name), \(zustand(kachel))"
    }

    static func schaltzeit(_ zeit: Date) -> Bool {
        var ort = Calendar(identifier: .gregorian)
        guard let zone = TimeZone(identifier: "Europe/Berlin") else { return false }
        ort.timeZone = zone
        return (8..<22).contains(ort.component(.hour, from: zeit))
    }

    static func freigegeben(_ kachel: Kachel, _ wunsch: Schaltwunsch, zur zeit: Date) -> Bool {
        guard schaltzeit(zeit), kachel.erreichbar else { return false }
        switch (kachel.art, wunsch.aktion) {
        case (.licht, .an), (.licht, .aus), (.szene, .ausloesen): return wunsch.wert == 0
        case (.licht, .helligkeit): return (0...100).contains(wunsch.wert)
        default: return false
        }
    }

    static func szenen(_ raum: Raum) -> [Kachel] {
        raum.geraete.filter { $0.art == .szene }
    }

    static func geraete(_ raum: Raum) -> [Kachel] {
        raum.geraete.filter { $0.art == .licht }
    }

    /// Ein Wunsch ist keine Messung. Die Oberfläche zeigt nur Antworten des Dienstes.
    static func erwartet(_ kachel: Kachel, _ wunsch: Schaltwunsch) -> Kachel {
        let an: Bool
        var helligkeit = kachel.helligkeit
        switch wunsch.aktion {
        case .an: an = true
        case .aus: an = false
        case .helligkeit:
            an = wunsch.wert > 0
            if wunsch.wert > 0 { helligkeit = wunsch.wert }
        case .ausloesen: return kachel
        }
        return Kachel(kennung: kachel.kennung, name: kachel.name, art: kachel.art, an: an, helligkeit: helligkeit,
                      erreichbar: kachel.erreichbar)
    }

    /// Wie viele Geräte eines Raums gerade an sind.
    static func anzahlAn(_ raum: Raum) -> Int {
        geraete(raum).filter { $0.an && $0.erreichbar }.count
    }

    /// Setzt den neuen Stand einer Kachel ein, den der Dienst nach dem Schalten zurückgibt.
    static func ersetzt(_ raeume: [Raum], durch neu: Kachel) -> [Raum] {
        raeume.map { raum in
            Raum(name: raum.name, geraete: raum.geraete.map { $0.kennung == neu.kennung ? neu : $0 })
        }
    }

    /// Satz unter der Überschrift, wenn der Dienst die Sperre nicht sicher findet und deshalb weniger zeigt.
    static func hinweis(_ wort: String) -> String? {
        wort == "sperre_unklar"
            ? "Die Freigabeliste ist unklar. Alle Schaltungen bleiben gesperrt."
            : nil
    }
}

/// Anzeigenamen der vier Raumtasten. Der Dienst verwendet zum Teil die kurzen Namen.
enum LichtRaum: String, CaseIterable, Identifiable {
    case wohnen = "Wohnzimmer", essen = "Esszimmer", kueche = "Küche", schlafen = "Schlafzimmer"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .wohnen: return "sofa"
        case .essen: return "fork.knife"
        case .kueche: return "stove"
        case .schlafen: return "bed.double"
        }
    }

    init?(name: String) {
        switch name {
        case "Wohnen", "Wohnzimmer": self = .wohnen
        case "Essen", "Esszimmer": self = .essen
        case "Küche": self = .kueche
        case "Schlafen", "Schlafzimmer": self = .schlafen
        default: return nil
        }
    }

    func finden(in raeumen: [Raum]) -> Raum? {
        let passend = raeumen.filter { LichtRaum(name: $0.name) == self }
        guard passend.count == 1, let raum = passend.first else { return nil }
        // Auch ein Ziel, das anderswo noch einmal auftaucht, ist nicht eindeutig.
        let alle = raeumen.flatMap(\.geraete)
        guard raum.geraete.allSatisfy({ kachel in
            !kachel.kennung.isEmpty && alle.filter { $0.kennung == kachel.kennung }.count == 1
        }) else { return nil }
        return raum
    }
}

/// Ein fester Wunsch für genau die angezeigten Lampen. In einem teilweise
/// beleuchteten Raum schaltet ein kurzer Tipp das verbleibende Licht aus.
struct RaumSchaltung: Equatable {
    let raum: LichtRaum
    let lampen: [Kachel]
    let einschalten: Bool

    var wunsch: Schaltwunsch { Schaltwunsch(aktion: einschalten ? .an : .aus, wert: 0) }
    var ziele: [Kachel] { lampen.filter { $0.an != einschalten } }

    init?(_ raum: LichtRaum, in raeumen: [Raum], einschalten: Bool? = nil) {
        guard let gefunden = raum.finden(in: raeumen) else { return nil }
        let lampen = HausRegeln.geraete(gefunden)
        guard !lampen.isEmpty, lampen.allSatisfy(\.erreichbar) else { return nil }
        let an = einschalten ?? !lampen.contains(where: \.an)
        guard lampen.contains(where: { $0.an != an }) else { return nil }
        self.raum = raum
        self.lampen = lampen
        self.einschalten = an
    }

    func bestaetigt(_ antwort: Kachel, fuer lampe: Kachel) -> Bool {
        antwort.art == .licht && antwort.kennung == lampe.kennung &&
        antwort.name == lampe.name && antwort.erreichbar && antwort.an == einschalten
    }
}

/// Eine widersprüchliche Rückmeldung kann noch dem vorherigen Stand entsprechen.
/// Nur lesen und vergleichen. Aus diesem Wert entsteht kein neuer Schaltauftrag.
enum Lichtabgleich {
    case lampe(Kachel, Schaltwunsch)
    case raum(RaumSchaltung)

    func bestaetigt(in raeumen: [Raum]) -> Bool {
        switch self {
        case let .lampe(kachel, wunsch):
            let soll = HausRegeln.erwartet(kachel, wunsch)
            guard let ist = raeumen.lazy.flatMap(\.geraete).first(where: { $0.kennung == soll.kennung }),
                  ist.art == .licht, ist.name == soll.name, ist.erreichbar, ist.an == soll.an else {
                return false
            }
            return wunsch.aktion != .helligkeit || !soll.an || ist.helligkeit == soll.helligkeit
        case let .raum(plan):
            guard let raum = plan.raum.finden(in: raeumen) else { return false }
            let licht = HausRegeln.geraete(raum)
            return licht.count == plan.lampen.count && plan.lampen.allSatisfy { lampe in
                licht.contains { plan.bestaetigt($0, fuer: lampe) }
            }
        }
    }
}

extension HausRegeln {
    static func aktuell(_ stand: Date?, jetzt: Date) -> Bool {
        guard let stand else { return false }
        return (0...90).contains(jetzt.timeIntervalSince(stand))
    }

    static func raumstand(_ raum: Raum) -> String {
        let lampen = geraete(raum)
        guard !lampen.isEmpty else { return "Keine Lampen" }
        let fehlen = lampen.filter { !$0.erreichbar }.count
        if fehlen > 0 { return "\(fehlen) nicht erreichbar" }
        let an = anzahlAn(raum)
        if lampen.count == 1 { return an == 1 ? "An" : "Aus" }
        if an == 0 { return "Alle aus" }
        return an == lampen.count ? "Alle an" : "\(an) von \(lampen.count) an"
    }
}

/// Das Hausprotokoll erlaubt einzelne Leseanfragen. Bei unverändertem Stand sowie
/// bei Netzfehlern langsamer lesen. Diese Zeiten gelten nie für Schaltbefehle.
struct HausTakt {
    private(set) var unveraendert = 0
    private(set) var fehler = 0

    mutating func gelesen(erfolg: Bool, geaendert: Bool) {
        fehler = erfolg ? 0 : min(5, fehler + 1)
        unveraendert = erfolg && !geaendert ? min(12, unveraendert + 1) : 0
    }

    func pause(licht: Bool, stromsparen: Bool) -> UInt64 {
        let sekunde: UInt64 = 1_000_000_000
        if fehler > 0 { return min(30, UInt64(1 << fehler)) * sekunde }
        if !licht { return 30 * sekunde }
        if stromsparen { return 5 * sekunde }
        if unveraendert >= 12 { return 4 * sekunde }
        return unveraendert < 6 ? 900_000_000 : 2 * sekunde
    }
}
