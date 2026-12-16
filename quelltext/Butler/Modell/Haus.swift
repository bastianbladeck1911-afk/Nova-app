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

    static func freigegeben(_ kachel: Kachel, _ wunsch: Schaltwunsch, zur zeit: Date) -> Bool {
        var ort = Calendar(identifier: .gregorian)
        guard let zone = TimeZone(identifier: "Europe/Berlin") else { return false }
        ort.timeZone = zone
        guard (8..<22).contains(ort.component(.hour, from: zeit)), kachel.erreichbar else { return false }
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

    /// Wie die Kachel nach dem Wunsch aussehen wird. Die App zeigt das sofort; die Antwort des Dienstes gilt danach.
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
