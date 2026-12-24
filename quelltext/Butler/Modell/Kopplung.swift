// Rechenregeln für das Koppeln mit dem Mini-PC (Auftrag 025). Keine Oberfläche, kein Netz, kein Speicher.
// Das Bild am Monitor des Mini-PCs enthält: wo der Dienst erreichbar ist, den Fingerabdruck seines Schlüssels und
// einen einmaligen Code. Ohne Monitor zeigt der Mini-PC dasselbe als einmaligen Text zum Einfügen.
// Im Quelltext der App steht nichts davon; alles kommt erst beim Scannen oder Einfügen.
// Die sechs Ziffern (Prüfzeichen) rechnet die App selbst (Auflage B3): aus dem Code, dem Fingerabdruck, den sie sich
// gemerkt hat, ihren zwei Schlüsseln und zwei Zufallswerten. Der Dienst rechnet für sich dasselbe. Redet die App mit
// einem fremden Rechner oder wurden Schlüssel vertauscht, kommen verschiedene Ziffern heraus.
// Das Fertig-Wort (Fund F1 der Sicherheit): Nach den richtigen Ziffern zeigt der Mini-PC ein kurzes Wort. Die App
// rechnet dasselbe Wort selbst und vergleicht, was du eintippst, bei sich. Sie fragt dazu keinen Server und zeigt das
// Wort nie an. Erst mit dem richtigen Wort gilt die App als verbunden: Ein fremder Server kann antworten, was er will.
// Der alte Koppelweg bleibt unverändert. Das WLAN-Prüfformat erfordert eine eigene Auswahl.
import Foundation

/// Inhalt des gescannten Bildes.
struct Koppelbild: Equatable {
    let adresse: String          // Rechner und Port im privaten Netz von Tailscale, nur Zahlen
    let fingerabdruck: String    // 64 Hex-Zeichen: nur mit diesem Schlüssel redet die App
    let code: String             // 32 Hex-Zeichen, gilt einmal und nur 5 Minuten

    var heimWLAN = false

    // Strikt getrennt vom bisherigen Text und JSON. Keine Suche nach Geräten.
    static func auswahl(_ text: String, heimWLAN: Bool) -> Koppelbild? {
        guard heimWLAN else { return lesen(text) }
        #if HEIMWLAN_PROBE
        guard text.utf8.count <= 400 else { return nil }
        let teile = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard teile.count == 4, teile[0] == "nova-wlan1", istHeimziel(teile[1]),
              istHex(teile[2], laenge: 64), istHex(teile[3], laenge: 32) else { return nil }
        return Koppelbild(adresse: teile[1], fingerabdruck: teile[2], code: teile[3], heimWLAN: true)
        #else
        return nil
        #endif
    }

    private struct Roh: Decodable {
        let v: Int
        let a: String
        let f: String
        let c: String
    }

    static let textMarke = "nova1/"

    /// Liest den Text aus dem Bild oder den eingefügten Koppeltext. Alles, was nicht genau die erwartete Form hat,
    /// ist kein Koppelbild.
    static func lesen(_ text: String) -> Koppelbild? {
        guard text.utf8.count <= 400 else { return nil }
        if let teile = textTeile(text) {
            guard teile.count == 4, istAdresse(teile[1]), istHex(teile[2], laenge: 64), istHex(teile[3], laenge: 32) else { return nil }
            return Koppelbild(adresse: teile[1], fingerabdruck: teile[2], code: teile[3])
        }
        guard let roh = try? JSONDecoder().decode(Roh.self, from: Data(text.utf8)), roh.v == 1 else { return nil }
        guard istHex(roh.f, laenge: 64), istHex(roh.c, laenge: 32), istAdresse(roh.a) else { return nil }
        return Koppelbild(adresse: roh.a, fingerabdruck: roh.f, code: roh.c)
    }

    /// Die Teile eines Koppeltexts „nova1/Adresse/Fingerabdruck/Code“. Leerzeichen und Zeilenumbrüche, die beim
    /// Kopieren aus einem schmalen Fenster hineingeraten, zählen nicht. Antwort nil: Das ist gar kein Koppeltext.
    private static func textTeile(_ text: String) -> [String]? {
        let dicht = String(text.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) })
        guard dicht.hasPrefix(textMarke) else { return nil }
        return dicht.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
    }

    /// Sieht der Text nach einem Koppeltext aus (auch nach einem kaputten oder halben)? Dann wird die Zwischenablage
    /// nach dem Einfügen geleert. Alles andere in der Zwischenablage gehört nicht der App und bleibt, wie es ist.
    static func istKoppeltext(_ text: String) -> Bool {
        text.hasPrefix("nova-wlan1/") || textTeile(String(text.prefix(2_000))) != nil
    }

    static func istHex(_ text: String, laenge: Int) -> Bool {
        text.utf8.count == laenge && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    /// Rechner und Port, sonst nichts, und nur aus dem privaten Netz von Tailscale (Fund F1): vier Zahlen mit Punkten,
    /// die erste 100, die zweite 64 bis 127, dann Doppelpunkt und Port. Kein Name (den könnte jemand woandershin zeigen
    /// lassen), keine andere Adresse, keine führenden Nullen, kein Pfad. Spiegel: tailnet_adresse im Dienst.
    static func istAdresse(_ text: String) -> Bool {
        guard let (a,b,_) = zahlen(text) else { return false }
        return a == 100 && (64...127).contains(b)
    }

    static func istHeimziel(_ text: String) -> Bool {
        guard let (a,b,d) = zahlen(text), (1...254).contains(d) else { return false }
        return a == 10 || (a == 172 && (16...31).contains(b)) || (a == 192 && b == 168)
    }

    private static func zahlen(_ text: String) -> (Int,Int,Int)? {
        guard text.utf8.count <= 21, text.utf8.allSatisfy({ $0 < 128 }) else { return nil }
        let haelften = text.split(separator: ":", omittingEmptySubsequences: false)
        guard text.utf8.count <= 21, haelften.count == 2, let port = zahl(haelften[1], hoechstens: 65_535), port >= 1 else { return nil }
        let teile = haelften[0].split(separator: ".", omittingEmptySubsequences: false).map { zahl($0, hoechstens: 255) }
        guard teile.count == 4, let a = teile[0], let b = teile[1], teile[2] != nil, let d = teile[3] else { return nil }
        return (a,b,d)
    }

    /// Eine Zahl aus den Ziffern 0 bis 9, ohne Vorzeichen und ohne führende Null. Alles andere: nil.
    private static func zahl(_ text: Substring, hoechstens: Int) -> Int? {
        guard (1...5).contains(text.count), text.allSatisfy({ ("0"..."9").contains($0) }), text.count == 1 || text.first != "0",
              let wert = Int(text), wert <= hoechstens else { return nil }
        return wert
    }
}

/// Was die App sich nach dem Koppeln merkt. Kein Geheimnis darunter: Die geheimen Schlüssel liegen im Chip des iPhones.
struct Kopplung: Codable, Equatable {
    var adresse: String
    var fingerabdruck: String
    var geraet: String           // Kennung, die der Dienst diesem iPhone gegeben hat
    var bestaetigt: Bool         // Fertig-Wort vom Mini-PC richtig eingetippt? Nur dann gilt die App als verbunden.
    var heimWLAN: Bool? = nil    // fehlend bei vorhandenen Kopplungen
    var erlaubt: Bool {
        guard Koppelbild.istHex(fingerabdruck,laenge:64) else { return false }
        if heimWLAN == true {
            #if HEIMWLAN_PROBE
            return Koppelbild.istHeimziel(adresse)
            #else
            return false
            #endif
        }
        return Koppelbild.istAdresse(adresse)
    }

    func zielPasst(host: String, port: Int, abdruck: String) -> Bool {
        erlaubt && adresse == host + ":" + String(port) && abdruck == fingerabdruck
    }

    var laufnummer: Int          // letzte benutzte laufende Nummer
}

enum Laufnummer {
    /// Die nächste laufende Nummer: immer größer als die letzte, und mindestens die Uhrzeit in Millisekunden.
    /// So bleibt sie auch nach einem Neuaufspielen der App größer als alles, was der Dienst schon gesehen hat.
    static func naechste(letzte: Int, jetzt: Date) -> Int {
        max(letzte + 1, Int(jetzt.timeIntervalSince1970 * 1000))
    }
}

/// Die Rechnung beim Koppeln. Spiegel von bau/dienst025/dienst/geraete.py (zusage, pruefzeichen); die Kreuzprobe
/// vergleicht beide Seiten mit denselben Werten.
enum Koppelrechnung {
    /// Ein frischer Zufallswert der App: 32 Bytes als 64 Hex-Zeichen, aus dem Zufallsgeber des Systems.
    static func zufall() -> String {
        var geber = SystemRandomNumberGenerator()
        return Hex.text((0..<32).map { _ in UInt8.random(in: UInt8.min...UInt8.max, using: &geber) })
    }

    /// Der Abdruck, mit dem sich die App auf ihre Schlüssel und ihren Zufallswert festlegt, ohne den Wert zu zeigen.
    static func zusage(schluesselGeraet: String, schluesselFreigabe: String, zufallApp: String) -> String {
        Hex.text(Sha256.abdruck("nova-zusage|\(schluesselGeraet)|\(schluesselFreigabe)|\(zufallApp)"))
    }

    /// Die sechs Ziffern, die das iPhone zeigt und die am Mini-PC eingetippt werden.
    static func pruefzeichen(code: String, fingerabdruck: String, schluesselGeraet: String, schluesselFreigabe: String,
                             zufallApp: String, zufallDienst: String) -> String {
        let teile = ["nova-koppeln-2", code, fingerabdruck, schluesselGeraet, schluesselFreigabe, zufallApp, zufallDienst]
        let abdruck = Sha256.abdruck(teile.joined(separator: "|"))
        let zahl = abdruck.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) } % 1_000_000
        let ziffern = String(zahl)
        return String(repeating: "0", count: 6 - ziffern.count) + ziffern
    }

    static let konsonanten = Array("BDFGHKLMNPRSTWZ")
    static let vokale = Array("AEIOU")
    static let unschoen = ["NAZI", "NEGER", "HURE", "PENIS", "FIK", "KAK", "PIMEL", "NUTE", "HOMO", "TOT", "TOD"]

    /// Das Fertig-Wort: sechs Buchstaben aus drei Silben (421.875 Wörter). Gerechnet aus denselben Werten wie die
    /// Ziffern, aber mit eigener Marke: Aus den Ziffern folgt das Wort nicht. Ein Wort mit einer unschönen Silbenfolge
    /// wird übersprungen; der Dienst nimmt dann dieselbe nächste Runde.
    static func fertigwort(code: String, fingerabdruck: String, schluesselGeraet: String, schluesselFreigabe: String,
                           zufallApp: String, zufallDienst: String) -> String {
        var wort = ""
        for runde in 0..<20 {
            let teile = ["nova-fertig-1", String(runde), code, fingerabdruck, schluesselGeraet, schluesselFreigabe, zufallApp, zufallDienst]
            let abdruck = Sha256.abdruck(teile.joined(separator: "|"))
            var zahl = abdruck.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) } % 421_875
            wort = ""
            for _ in 0..<3 {
                let silbe = Int(zahl % 75)
                zahl /= 75
                wort.append(konsonanten[silbe / 5])
                wort.append(vokale[silbe % 5])
            }
            if !unschoen.contains(where: { wort.contains($0) }) { break }
        }
        return wort
    }
}

/// Ein laufendes Koppeln in der App, vom Zeigen der Ziffern bis zum Fertig-Wort (Fund F1). Reine Rechnung.
/// Das erwartete Wort bleibt hier drin: Es wird nie angezeigt und nie gesendet, nur verglichen.
struct Koppelversuch: Equatable {
    enum Ergebnis: Equatable {
        case stimmt       // jetzt, und nur jetzt, darf die App als verbunden gelten
        case nochmal      // vertippt
        case verworfen    // zu oft falsch: Das Koppeln ist vorbei
    }

    static let versuche = 5
    static let laenge = 6

    let ziffern: String
    private let wort: String
    private(set) var falsch = 0
    private(set) var erledigt = false

    init(ziffern: String, wort: String) {
        self.ziffern = ziffern
        self.wort = wort
    }

    /// So, wie du es tippen darfst: groß oder klein, mit Leerzeichen dazwischen.
    static func bereinigt(_ eingabe: String) -> String {
        String(eingabe.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }).uppercased()
    }

    /// Sieht die Eingabe nach einem ganzen Fertig-Wort aus? Dann wird der Knopf „Verbinden“ bedienbar.
    static func vollstaendig(_ eingabe: String) -> Bool {
        let text = bereinigt(eingabe)
        return text.count == laenge && text.allSatisfy { Koppelrechnung.konsonanten.contains($0) || Koppelrechnung.vokale.contains($0) }
    }

    /// Vergleicht die Eingabe mit dem selbst gerechneten Wort. Ein Versuch, der gar kein ganzes Wort ist, zählt nicht.
    /// Nach dem ersten „stimmt“ oder nach fünf falschen Wörtern ist der Versuch erledigt und sagt nur noch „verworfen“.
    mutating func pruefen(_ eingabe: String) -> Ergebnis {
        guard !erledigt, wort.count == Koppelversuch.laenge else { return .verworfen }
        guard Koppelversuch.vollstaendig(eingabe) else { return .nochmal }
        if Koppelversuch.bereinigt(eingabe) == wort {
            erledigt = true
            return .stimmt
        }
        falsch += 1
        if falsch >= Koppelversuch.versuche {
            erledigt = true
            return .verworfen
        }
        return .nochmal
    }

    /// Was eine Antwort des Servers bewirken darf, solange das Fertig-Wort fehlt: nie „verbunden“. Sie kann nur sagen,
    /// dass das Koppeln am Mini-PC verworfen wurde oder abgelaufen ist. Antwort: Ist es vorbei?
    static func vorbei(_ grund: Grund) -> Bool {
        switch grund {
        case .ok, .wartetAufBestaetigung, .zaehlerAlt, .zuVieleNachrichten, .stoerung: return false
        default: return true
        }
    }
}

/// Sechs Ziffern als „123 456“, damit sie sich leichter ablesen und abtippen lassen.
enum Pruefzeichen {
    static func lesbar(_ zeichen: String) -> String {
        guard zeichen.count == 6 else { return zeichen }
        return zeichen.prefix(3) + " " + zeichen.suffix(3)
    }
}

/// Wie es um die Verbindung steht. Die Oberfläche zeigt dazu je einen Satz.
enum VerbindungsStand: Equatable {
    case nichtGekoppelt
    case wartetAufBestaetigung(String)   // mit dem Prüfzeichen
    case verbunden
    case nichtErreichbar
    case abgelehnt(Grund)

    var satz: String {
        switch self {
        case .nichtGekoppelt: return "Noch nicht mit Nova zu Hause verbunden."
        case .wartetAufBestaetigung: return "Fast fertig: Ziffern am Mini-PC eintippen, dann das Fertig-Wort hier."
        case .verbunden: return "Verbunden mit Nova zu Hause."
        case .nichtErreichbar: return "Offline. Bitte die gewählte Verbindung prüfen."
        case .abgelehnt(let grund): return grund.satz
        }
    }
}

extension Grund {
    /// Ein Satz in einfachen Worten für jede Ablehnung des Dienstes.
    var satz: String {
        switch self {
        case .ok: return "In Ordnung."
        case .formFalsch, .versionFalsch: return "App und Nova passen nicht zusammen. Bitte die App aktualisieren."
        case .codeFalsch: return "Bild oder Text gelten nicht mehr. Starte das Koppeln am Mini-PC neu."
        case .unbekanntesGeraet: return "Nova kennt dieses iPhone nicht mehr. Bitte neu koppeln."
        case .geraetGesperrt: return "Dieses iPhone wurde bei Nova gesperrt."
        case .wartetAufBestaetigung: return "Tippe erst die sechs Ziffern am Mini-PC ein."
        case .zaehlerAlt, .unterschriftFalsch: return "Nova hat die Nachricht nicht angenommen. Versuch es noch einmal."
        case .nurFaceId: return "Dafür braucht es Face ID."
        case .zuVieleNachrichten: return "Nova ist noch beschäftigt. Einen Moment bitte."
        case .nichtErlaubt: return "Das darf hier nicht geschaltet werden."
        case .hausNichtErreichbar: return "Nova erreicht das Haus gerade nicht."
        case .vorschlagUnbekannt, .frageUnbekannt: return "Das gibt es nicht mehr."
        case .abgelaufen: return "Das ist abgelaufen."
        case .schonBeantwortet: return "Das ist schon beantwortet."
        case .pruefwertPasstNicht: return "Die Frage hat sich geändert. Lies sie bitte neu."
        case .browserNichtErreichbar: return "Nova erreicht den Browser am Mini-PC gerade nicht."
        case .stoerung: return "Bei Nova ist etwas schiefgegangen. Versuch es gleich noch einmal."
        }
    }
}

enum Hex {
    /// Bytes als Hex-Text in Kleinbuchstaben, so wie der Vertrag Schlüssel und Unterschriften verlangt.
    static func text<Folge: Sequence>(_ bytes: Folge) -> String where Folge.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
