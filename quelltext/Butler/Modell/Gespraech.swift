// Das Gespräch auf der Startseite (Auftrag 025). Nur Rechenregeln, keine Oberfläche, kein Netz.
// Der Verlauf liegt beim Dienst auf dem Mini-PC. Die App lädt ihn beim Öffnen und hält ihn nur im Arbeitsspeicher:
// Beim Schließen ist er hier weg und kommt beim nächsten Öffnen wieder vom Mini-PC.
import Foundation

struct Gespraech: Equatable {
    /// Grenze pro Versand. Längere Entwürfe bleiben vollständig bearbeitbar.
    static let hoechstlaenge = Vertrag.textHoechstens
    /// So viele Beiträge lädt die App auf einmal.
    static let seite = 30

    private(set) var beitraege: [Beitrag] = []
    /// Gibt es beim Dienst noch ältere Beiträge als die geladenen?
    private(set) var mehrAeltere = false

    static func bereinigt(_ roh: String) -> String {
        roh.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func passt(_ roh: String) -> Bool {
        bereinigt(roh).unicodeScalars.count <= hoechstlaenge
    }

    /// Nummer, vor der ältere Beiträge nachgeladen werden. 0: es ist noch nichts geladen.
    var aeltesteNummer: Int { beitraege.first?.nr ?? 0 }

    /// Übernimmt eine geladene Seite. „aeltere“: Die Seite liegt vor dem, was schon da ist.
    mutating func uebernehmen(_ verlauf: Verlauf, aeltere: Bool = false) {
        if aeltere || beitraege.isEmpty {
            mehrAeltere = verlauf.mehr
        }
        aufnehmen(verlauf.beitraege)
    }

    /// Nimmt Beiträge auf: nach Nummer geordnet, jede Nummer nur einmal (der neuere Stand gewinnt).
    mutating func aufnehmen(_ neue: [Beitrag]) {
        var nachNummer: [Int: Beitrag] = [:]
        for beitrag in beitraege + neue {
            nachNummer[beitrag.nr] = beitrag
        }
        beitraege = nachNummer.values.sorted { $0.nr < $1.nr }
    }

    mutating func leeren() {
        beitraege = []
        mehrAeltere = false
    }
}

extension Beitrag {
    var vonNova: Bool { wer == "nova" }
}

enum Diktat {
    /// Setzt Gesprochenes hinter das, was schon in der Chatzeile stand. Ohne Gesprochenes bleibt die Zeile unverändert.
    static func zusammen(vorher: String, gesprochen: String) -> String {
        let neu = gesprochen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !neu.isEmpty else { return vorher }
        let alt = vorher.trimmingCharacters(in: .whitespacesAndNewlines)
        return alt.isEmpty ? neu : alt + " " + neu
    }
}

// Zwischenstände desselben Zeitraums sind Korrekturen. Nach Pausen
// beginnt das iPhone manchmal wieder mit einem einzelnen Wort.
struct DiktatVerlauf {
    private var fertig = ""
    private var laufend = ""
    private var beginn: TimeInterval?
    private var ende: TimeInterval?
    private var gemeinsam: TimeInterval?
    private var doppelt = 0

    var text: String {
        guard doppelt > 0 else {
            return Diktat.zusammen(vorher: fertig, gesprochen: laufend)
        }
        let links = fertig.split(whereSeparator: \.isWhitespace).suffix(doppelt).map(Self.wort)
        let rechts = laufend.split(whereSeparator: \.isWhitespace)
        let anfang = rechts.prefix(doppelt).map(Self.wort)
        for n in (1...doppelt).reversed() where n <= min(links.count, anfang.count) {
            if links.suffix(n).elementsEqual(anfang.prefix(n)) {
                return Diktat.zusammen(vorher: fertig, gesprochen: rechts.dropFirst(n).joined(separator: " "))
            }
        }
        return Diktat.zusammen(vorher: fertig, gesprochen: laufend)
    }

    private static func wort(_ s: Substring) -> String {
        String(s).lowercased().trimmingCharacters(in: .punctuationCharacters)
    }

    mutating func naechsterAbschnitt(mitUeberlappung: Bool, wechselBei: TimeInterval? = nil) {
        fertig = text
        laufend = ""
        gemeinsam = nil
        doppelt = mitUeberlappung ? 10 : 0
        if mitUeberlappung, let wechselBei, let ende, ende > 0, wechselBei > 0 {
            gemeinsam = max(0, ende - wechselBei)
        }
        beginn = nil
        ende = nil
    }

    mutating func uebernehmen(_ roh: String, von: TimeInterval? = nil, bis: TimeInterval? = nil,
                              wortzeiten: [TimeInterval] = []) {
        let neu = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !neu.isEmpty else { return }
        if !laufend.isEmpty {
            let alt = laufend.split(whereSeparator: \.isWhitespace).map(Self.wort)
            let jetzt = neu.split(whereSeparator: \.isWhitespace).map(Self.wort)
            let spaeter = von.map { start in
                start > (beginn ?? start) + 0.35 && start >= (ende ?? start) - 0.10
            } ?? false
            let gleicherStart = von.map { abs($0 - (beginn ?? -1)) < 0.18 } ?? false
            let nochGleicheZeit = gleicherStart && (bis ?? 0) > 0 && (bis ?? 0) + 0.2 >= (ende ?? 0)
            let gleich = zip(alt, jetzt).prefix(while: { $0 == $1 }).count
            let ruecksprung = alt.count > jetzt.count &&
                (gleich == jetzt.count || alt.suffix(jetzt.count).elementsEqual(jetzt))
            if spaeter {
                naechsterAbschnitt(mitUeberlappung: false)
            } else if ruecksprung {
                return
            } else {
                // Manche Zwischenstände haben keine Zeiten. Auch dann zusammengezogene
                // Wörter, Zahlen und Korrekturen mitten im Satz nur einmal übernehmen.
                let gleichesEnde = zip(alt.reversed(), jetzt.reversed()).prefix(while: { $0 == $1 }).count
                let aehnlich = alt.joined() == jetzt.joined() ||
                    (gleich >= 2 && gleich + gleichesEnde >= alt.count - 2 && gleichesEnde > 0) ||
                    (gleichesEnde >= 3 && gleichesEnde + gleich >= alt.count - 2)
                let bruch = jetzt.count < alt.count ||
                    (gleich == 0 && !neu.lowercased().hasPrefix(laufend.lowercased())) ||
                    (gleich > 0 && gleich + 2 < alt.count && gleich * 2 < alt.count)
                // Nie einen langen Block zugunsten eines kurzen, fremden Restes verwerfen.
                let kurz = jetzt.count * 2 < alt.count && gleich == 0
                if bruch && !aehnlich && (!nochGleicheZeit || kurz) {
                    naechsterAbschnitt(mitUeberlappung: true)
                }
            }
        }
        // Nur Wörter entfernen, deren Ton auch tatsächlich im vorigen Abschnitt lag.
        if let gemeinsam, !wortzeiten.isEmpty, (bis ?? 0) > 0 {
            doppelt = min(10, wortzeiten.prefix(while: { $0 < gemeinsam - 0.04 }).count)
        }
        laufend = neu
        beginn = von ?? beginn
        ende = bis ?? ende
    }
}

enum Tageszeit {
    /// Gruß nach der Stunde (0 bis 23). Ohne Namen: Die Ablage ist öffentlich.
    static func gruss(stunde: Int) -> String {
        switch stunde {
        case 5..<11: return "Guten Morgen."
        case 11..<18: return "Hallo."
        case 18..<23: return "Guten Abend."
        default: return "Noch wach?"
        }
    }
}
