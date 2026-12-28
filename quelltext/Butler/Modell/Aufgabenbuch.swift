import Foundation

struct Eigenstand: Codable, Equatable, Identifiable {
    var platz, titel, status, tag, uhr, version: String
    var id: String { platz }
    var termin: String {
        let datum = tag.split(separator: "-").reversed().joined(separator: ".")
        return [datum, uhr.isEmpty ? "" : uhr + " Uhr"].filter { !$0.isEmpty }.joined(separator: " um ")
    }
}
struct Aenderung: Codable, Equatable {
    var nummer = UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:"")
    var ziel: Eigenstand
    var phase = "lokal"
}
struct Aufgabenbuch: Codable, Equatable {
    var stand = 1
    var revision = -1
    var liste = [Eigenstand]()
    var ausgang = [Aenderung]()
    var zuletzt = [String]()
    var klaerung: [String] = []
    var offen: Bool { !ausgang.isEmpty }
    var hinweis: String {
        if ausgang.contains(where: { $0.phase == "konflikt" }) { return "Abweichender Stand. Beide Fassungen bleiben erhalten." }
        if ausgang.contains(where: { $0.phase == "versucht" }) { return "Empfang ungeklärt. Nur der Beleg wird geprüft." }
        return offen ? "Auf dem iPhone gespeichert. Abgleich ausstehend." : ""
    }
    func meldung(fuer a: Eigenstand) -> String {
        let stand = a.status == "fertig" ? "Erledigt" : a.status == "wartet" ? "Pausiert" : a.status == "offen" ? "Offen" : "In Prüfung"
        let phase = ausgang.first { $0.ziel.platz == a.platz }?.phase
        switch phase {
        case "lokal": return stand + " · Auf dem iPhone gespeichert"
        case "versucht": return stand + " · Empfang unbestätigt"
        case "konflikt": return stand + " · Abweichung prüfen"
        default: return stand + " · Letzter Abgleich"
        }
    }

    func darfAbhaken(_ a: Eigenstand) -> Bool {
        guard ["offen","wartet"].contains(a.status), liste.contains(a) else { return false }
        return !ausgang.contains { $0.ziel.platz == a.platz && $0.phase != "lokal" }
    }

    // Der sichtbare Datensatz zählt, auch bei identischen Titeln.
    mutating func abhaken(_ a: Eigenstand) -> Bool {
        guard darfAbhaken(a) else { return false }
        var fertig = a
        fertig.status = "fertig"
        setzen(fertig)
        klaerung = []
        zuletzt = [a.platz]
        return true
    }

    static func datei(_ geraet: String) throws -> URL {
        guard !geraet.isEmpty, geraet.count <= 100, geraet.utf8.allSatisfy({
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
        }) else { throw Fehler.ablage }
        let fm = FileManager.default
        let basis = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var ort = basis.appendingPathComponent("EigeneAufgaben", isDirectory: true)
        try fm.createDirectory(at: ort, withIntermediateDirectories: true)
        #if os(iOS)
        var werte = URLResourceValues()
        werte.isExcludedFromBackup = true
        try ort.setResourceValues(werte)
        #endif
        return ort.appendingPathComponent(geraet + ".json")
    }
    enum Fehler: Error { case ablage }
    static func lesen(_ ort: URL) throws -> Self {
        let buch = try JSONDecoder().decode(Self.self, from: Data(contentsOf: ort))
        guard buch.stand == 1, Set(buch.liste.map(\.platz)).count == buch.liste.count,
              Set(buch.ausgang.map(\.nummer)).count == buch.ausgang.count,
              Set(buch.ausgang.map { $0.ziel.platz }).count == buch.ausgang.count,
              buch.ausgang.allSatisfy({ buch.liste.contains($0.ziel) && ["lokal","versucht","konflikt"].contains($0.phase) })
        else { throw Fehler.ablage }
        return buch
    }
    func speichern(_ ort: URL) throws {
        guard stand == 1, Set(liste.map(\.platz)).count == liste.count,
              Set(ausgang.map { $0.ziel.platz }).count == ausgang.count,
              Set(ausgang.map(\.nummer)).count == ausgang.count,
              ausgang.allSatisfy({ liste.contains($0.ziel) && ["lokal","versucht","konflikt"].contains($0.phase) })
        else { throw Fehler.ablage }
        let daten = try JSONEncoder().encode(self)
        #if os(iOS)
        try daten.write(to: ort, options: [.atomic, .completeFileProtection])
        #else
        try daten.write(to: ort, options: .atomic)
        #endif
        guard try Self.lesen(ort) == self else { throw Fehler.ablage }
    }
    mutating func laden(_ neu: MeineBasis, abschliessen nummer: String? = nil) throws {
        guard neu.aufgabenVersion == 1, let nr = neu.folgeAufgaben, nr >= 0, nr >= revision else { throw Fehler.ablage }
        var frisch = try neu.aufgaben.map { a -> Eigenstand in
            guard let version = a.fassung, !version.isEmpty else { throw Fehler.ablage }
            return Eigenstand(platz: a.platz, titel: a.titel, status: a.status, tag: a.tag ?? "", uhr: a.uhr ?? "", version: version)
        }
        guard Set(frisch.map(\.platz)).count == frisch.count else { throw Fehler.ablage }
        // Bei gleicher Folge darf sich die Reihenfolge ändern, der bestätigte Inhalt aber nicht.
        // Ein lokaler Entwurf überdeckt seine Serverfassung bis zum Beleg oder zur Konfliktwahl.
        if nr == revision {
            let lokal = Set(ausgang.map { $0.ziel.platz })
            func bestaetigt(_ werte: [Eigenstand]) -> [Eigenstand] {
                werte.filter { !lokal.contains($0.platz) }.sorted { $0.platz < $1.platz }
            }
            guard bestaetigt(frisch) == bestaetigt(liste) else { throw Fehler.ablage }
        }
        if let nummer {
            guard let i = ausgang.firstIndex(where: { $0.nummer == nummer }) else { throw Fehler.ablage }
            ausgang.remove(at: i)
        }
        let alt = liste
        for posten in ausgang {
            frisch.removeAll { $0.platz == posten.ziel.platz }
            frisch.append(posten.ziel)
        }
        liste = frisch
        if liste != alt && !klaerung.isEmpty { klaerung = [""] }
        revision = nr
    }
    static func tag(_ jetzt: Date, morgen: Bool) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let d = c.dateComponents([.year,.month,.day], from: c.date(byAdding: .day, value: morgen ? 1 : 0, to: jetzt)!)
        return String(format: "%04d-%02d-%02d",d.year!,d.month!,d.day!)
    }
    private func titelOK(_ t: String) -> Bool {
        !t.isEmpty && t.count <= 100 && t == t.trimmingCharacters(in: .whitespacesAndNewlines) &&
        t.range(of: #"(?i)[@\p{C}]|://|[a-z0-9_-]{32,}|passwort|kennwort|zugangscode|api.schlüssel"#, options: .regularExpression) == nil
    }
    private static func norm(_ s: String) -> String {
        s.folding(options: [.caseInsensitive], locale: Locale(identifier: "de_DE")).replacingOccurrences(of: "ß", with: "ss")
            .split(separator: " ").joined(separator: " ")
    }
    // Allgemeine Wörter benennen keine Aufgabe. Ein Name nur aus solchen Wörtern („Alles“, „Das“, „Heute“)
    // trifft allein den vollständigen Titel, nie einen Teil. Dieselbe Liste steht in Server/dienst/aufgaben.py.
    static let allgemein = Set(("alles alle allem allen das dies dieses diese diesen dieser die der den dem des es sie er ihn ihm ihr " +
        "wir ich du mir mich dir dich man beide beides beiden etwas nichts eins ein eine einen einer einem eines " +
        "mein meine meinen meiner meins dein deine jetzt nun schon bereits heute morgen gestern hier da dort damit davon " +
        "so auch noch mal doch eben gerade fast bald gleich sofort endlich nur ganz sehr ja nein ok okay gut " +
        "und oder aber mit für von vom zu zum zur im in am an auf aus bei nach vor um bis " +
        "ist sind war waren wird wurde bin hat habe hab haben hast hatte kann muss soll was wer wie wo wann warum " +
        "nicht kein keine keinen viel mehr rest erste zweite letzte andere anderen selbst wieder immer dann danach vorher " +
        "aufgabe aufgaben " +
        // Wörter für Verneinung, Bedingung und fremde Listen (siehe vorsicht): allein nie ein Aufgabenname.
        "nie niemals keiner keinem ausser ohne statt wenn falls ob vielleicht kalender termin termine terminen " +
        "erinnerung erinnerungen reminder reminders apple icloud outlook google").split(separator: " ").map(String.init))
    private static func nurAllgemein(_ n: String) -> Bool {
        n.split(separator: " ").allSatisfy { allgemein.contains(String($0)) }
    }
    // Der Text nach einer Rückfrage war keine Antwort darauf. Er wird weder ausgeführt noch gesendet (siehe Nova.eigen).
    static let verworfen = "Das war keine eindeutige Antwort auf meine Rückfrage. Nichts geändert, nichts gesendet. Die Rückfrage ist damit beendet."
    private static let keinZurueck = "Rückgängig machen kann Nova bei eigenen Aufgaben noch nicht. Ich habe nichts geändert. "
    private static let zurueck = #"(?:(?:hey )?nova[, ]+)?(?:(?:kannst|könntest|würdest) du )?(?:(?:bitte )?(?:mache?n? )?(?:das |es |den haken |die änderung )?(?:bitte )?(?:wieder )?rückgängig(?: machen)?(?: bitte)?|undo|(?:das |den haken )?(?:bitte )?zurücknehmen|nimm (?:das|den haken) (?:bitte )?(?:wieder )?zurück|das war (?:falsch|ein fehler|ein versehen))"#
    // Anrede, Bitte und Artikel gehören nicht zum Titel. Gilt nur, wenn der Name so, wie er dasteht, nichts trifft.
    private func finden(_ name: String) -> (name: String, treffer: [Int]) {
        let direkt = suchen(name)
        if !direkt.isEmpty { return (name, direkt) }
        var k = name
        for muster in [#"^(?i)(?:hey )?nova[, ]+"#, #"^(?i)(?:kannst|könntest|würdest) du "#, #"^(?i)bitte "#,
                       #"^(?i)(?:die |meine )?aufgaben? "#, #"^(?i)(?:die|der|das|den|meine|mein|meinen) "#, #"(?i) bitte$"#] {
            if let r = k.range(of: muster, options: .regularExpression) { k.removeSubrange(r) }
        }
        k = k.trimmingCharacters(in: .whitespaces)
        return k.isEmpty || k == name ? (name, []) : (k, suchen(k))
    }
    // Aufzählung wie am Nova-Server: „und“ oder Komma. Ein Titel, der selbst so etwas enthält, wird vorher als Ganzes gesucht.
    private static func einzeln(_ name: String) -> [String] {
        name.replacingOccurrences(of: #"\s*[,;]\s*(?:und )?| und "#, with: "\u{1}", options: .regularExpression)
            .components(separatedBy: "\u{1}").filter { !$0.isEmpty }
    }
    private func bekannt(_ name: String) -> Bool {
        !finden(name).treffer.isEmpty || Self.einzeln(name).contains { !finden($0).treffer.isEmpty }
    }
    // Wo der Haken steht: nur auf dem iPhone, unterwegs oder vom Nova-Server abgeglichen.
    private func abgleichSatz(_ platz: String) -> String? {
        switch ausgang.first(where: { $0.ziel.platz == platz })?.phase {
        case "lokal": return "Der Abgleich mit dem Nova-Server steht noch aus."
        case "versucht": return "Der Empfang beim Nova-Server ist noch unbestätigt."
        case "konflikt": return "Der Nova-Server hat einen abweichenden Stand."
        default: return nil
        }
    }
    private func standSatz(_ a: Eigenstand) -> String {
        guard a.status == "fertig" else { return a.titel + " ist hier nicht erledigt." }
        if let offen = abgleichSatz(a.platz) { return a.titel + " ist lokal erledigt. " + offen }
        return a.titel + " ist erledigt. Stand vom letzten Abgleich mit dem Nova-Server."
    }
    private static let vorsicht = #"(?i)(?<![\p{L}\p{N}])(?:nicht|nie|niemals|kein\w*|außer|ausser|ohne|statt|wenn|falls|ob|vielleicht|kalender|termin\w*|erinnerung\w*|reminders?|apple|icloud|outlook|google)(?![\p{L}\p{N}])"#
    // Wie am Nova-Server: der ganze Titel, sonst ganze Wörter an beliebiger Stelle des Titels.
    private func suchen(_ name: String, in auswahl: [Int]? = nil) -> [Int] {
        let n = Self.norm(name)
        let moeglich = auswahl ?? liste.indices.filter { liste[$0].status != "archiv" }
        let genau = moeglich.filter { Self.norm(liste[$0].titel) == n }
        if !genau.isEmpty || n.isEmpty || Self.nurAllgemein(n) { return genau }
        return moeglich.filter { (" " + Self.norm(liste[$0].titel) + " ").contains(" " + n + " ") }
    }
    private mutating func setzen(_ a: Eigenstand) {
        liste.removeAll { $0.platz == a.platz }
        liste.append(a)
        ausgang.removeAll { $0.ziel.platz == a.platz }
        ausgang.append(Aenderung(ziel: a))
    }
    mutating func bearbeiten(_ roh: String, jetzt: Date) -> String? {
        let text = roh.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        // Eine Frage ist kein Auftrag. Ausnahme ist nur die höfliche Bitte („Kannst du … abhaken?“).
        let frage = roh.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?")
        var bitte = false
        func teile(_ muster: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: "(?i)^" + muster + "$"),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex...,in: text)) else { return nil }
            return (1..<m.numberOfRanges).map { i in
                Range(m.range(at:i),in:text).map { String(text[$0]) } ?? ""
            }
        }
        if teile("(?:schon )?abgehakt") != nil {
            let zeilen = zuletzt.compactMap { id in liste.first { $0.platz == id } }
            guard !zeilen.isEmpty, zeilen.count == zuletzt.count else {
                return klaerung.count == 4 ? "Die Auswahl ist noch offen. Dafür habe ich nichts gespeichert." : "Welche Aufgabe meinst du?"
            }
            return zeilen.map { standSatz($0) }.joined(separator:" ")
        }
        // Rückgängig gibt es nicht: Der Nova-Server kann einen Haken nicht wieder öffnen. Ehrlich sagen, nichts senden.
        if teile(Self.zurueck) != nil {
            let zeilen = zuletzt.compactMap { id in liste.first { $0.platz == id } }
            if !zeilen.isEmpty, zeilen.count == zuletzt.count {
                return Self.keinZurueck + zeilen.map { standSatz($0) }.joined(separator:" ")
            }
        }
        // Dieselbe Bitte mit Titel („Blumen gießen ist doch nicht erledigt“), nur für genau eine erledigte eigene Aufgabe.
        if !frage, let x = teile(#"(.+?) (?:ist|sind) (?:doch |noch |gar )?nicht (?:erledigt|fertig|abgehakt)"#)
                    ?? teile(#"(.+?) (?:bitte )?wieder (?:öffnen|aufmachen)"#) {
            let f = finden(x[0]).treffer
            if f.count == 1, liste[f[0]].status == "fertig" { return Self.keinZurueck + standSatz(liste[f[0]]) }
        }
        var name = "", neu = "", datum = "", zeit = ""
        var aktion = "fertig"
        // Nur die nächste Nachricht darf die Auswahl treffen: der Titel, ein eindeutiges Wort daraus
        // oder ein neuer vollständiger Auftrag. Alles andere verbraucht die Auswahl ohne Änderung.
        var gewaehlt = false
        let nachRueckfrage = !klaerung.isEmpty
        if nachRueckfrage {
            let auswahl = klaerung
            klaerung = []
            if auswahl.count == 4, !frage {
                let moeglich = suchen(auswahl[1])
                var wahl = suchen(text, in: moeglich)
                var mehrere = false
                if wahl.isEmpty, auswahl[0] == "fertig" {
                    // Ausdrücklich mehrere vollständige Titel aus der Auswahl („Blumen gießen und Blumen kaufen“).
                    let einzeln = Self.norm(text).components(separatedBy: " und ").map { t in
                        moeglich.filter { Self.norm(liste[$0].titel) == t }
                    }
                    if einzeln.count > 1, einzeln.allSatisfy({ $0.count == 1 }), Set(einzeln.map { $0[0] }).count == einzeln.count {
                        wahl = einzeln.map { $0[0] }
                        mehrere = true
                    }
                }
                if wahl.count == 1 || mehrere {
                    gewaehlt = true
                    aktion = auswahl[0]; name = wahl.map { liste[$0].titel }.joined(separator: " und "); neu = auswahl[2]; datum = auswahl[3]
                    if let t = datum.split(separator:" ").last, t.contains(":") { zeit = String(t); datum = String(datum.prefix(10)) }
                } else if wahl.count > 1 {
                    // Die Antwort gehört zur Rückfrage, reicht aber noch nicht. Die Auswahl bleibt offen.
                    klaerung = auswahl
                    return "Das passt noch zu mehreren Aufgaben: " + wahl.map { liste[$0].titel }.joined(separator:", ") +
                        ". Nichts geändert. Antworte mit dem ganzen Titel."
                }
            }
        }
        if gewaehlt {
        } else if let x = teile(#"(.+?) (?:ist|sind) (?:jetzt |nun |schon |bereits )?(?:erledigt|fertig|abgehakt)"#) {
            name = x[0]
        } else if let x = teile(#"(.+?) (?:kannst du |könntest du |darfst du )?(?:bitte )?abhaken(?: bitte)?"#)
                    ?? teile(#"(?:(?:hey )?nova[, ]+)?(?:bitte )?hake? (?:bitte )?(?:meine )?(?:aufgabe )?(.+?) (?:bitte )?ab"#) {
            name = x[0]
            bitte = text.range(of: #"^(?i)(?:(?:hey )?nova[, ]+)?(?:kannst|könntest|würdest) du "#, options: .regularExpression) != nil
        } else if let x = (teile(#"(.+?) (?:habe?|hab) ich (?:jetzt |schon |bereits )?(?:erledigt|abgehakt)"#)
                    ?? teile(#"ich habe? (.+?) (?:jetzt |schon |bereits )?(?:erledigt|abgehakt)"#)
                    ?? teile(#"(.+?) (?:erledigt|abgehakt)"#)), bekannt(x[0]) {
            // Die kurze Form gilt nur, wenn sie eine eigene Aufgabe trifft. Sonst bleibt der Satz beim Chat.
            name = x[0]
        } else if let x = teile(#"(?:lege|leg) (?:bitte )?(?:die |eine )?aufgabe (.+?)(?: (heute|morgen))?(?: um (\d{1,2})(?::(\d\d))?(?: uhr)?)? an"#) {
            neu = x[0]; aktion = "neu"
            if !x[1].isEmpty { datum = Self.tag(jetzt, morgen:x[1].lowercased() == "morgen") }
            if !x[2].isEmpty {
                guard let h = Int(x[2]), h < 24, let m = Int(x[3].isEmpty ? "0" : x[3]), m < 60 else { return "Ungültige Uhrzeit. Nichts geändert." }
                zeit = String(format: "%02d:%02d", h, m)
            }
        } else if let x = teile(#"wann (?:muss ich |soll ich |ist )(.+?)(?: fällig)?"#) {
            let f = suchen(x[0])
            guard f.count == 1 else { return "Keine eindeutige eigene Aufgabe gefunden." }
            let a = liste[f[0]]
            return a.titel + " · " + (a.termin.isEmpty ? "Kein Termin gesetzt." : a.termin)
        } else if let x = teile(#"benenne (.+?) in (.+?) um"#) {
            name = x[0]; neu = x[1]; aktion = "um"
        } else if let x = teile(#"(.+?) auf (heute|morgen)(?: um (\d{1,2})(?::(\d\d))?(?: uhr)?)? verschieben"#)
                    ?? teile(#"verschiebe (.+?) auf (heute|morgen)(?: um (\d{1,2})(?::(\d\d))?(?: uhr)?)?"#) {
            name = x[0]; aktion = "tag"
            datum = Self.tag(jetzt, morgen: x[1].lowercased() == "morgen")
            if !x[2].isEmpty {
                guard let h = Int(x[2]), h < 24, let m = Int(x[3].isEmpty ? "0" : x[3]), m < 60 else { return "Ungültige Uhrzeit. Nichts geändert." }
                zeit = String(format: "%02d:%02d",h,m)
            }
        } else if teile(#".*(?:verschieben|benenne|abhaken|hake? .+ ab|ist erledigt|lege? .+ aufgabe .+).*"#) != nil {
            zuletzt = []
            return "Die Änderung ist unklar. Nichts gespeichert."
        } else { return nachRueckfrage ? Self.verworfen : nil }
        zuletzt = []
        if aktion == "fertig" && !gewaehlt {
            if frage && !bitte {
                let ziele = (finden(name).treffer.isEmpty ? Self.einzeln(name) : [name]).map { finden($0).treffer }
                guard ziele.allSatisfy({ $0.count == 1 }) else { return "Ich habe nichts geändert. Nenne zum Abhaken bitte nur den Aufgabentitel." }
                zuletzt = ziele.map { liste[$0[0]].platz }
                return ziele.map { standSatz(liste[$0[0]]) }.joined(separator:" ") + " Ich habe nichts geändert."
            }
            // Verneinung, Bedingung oder eine fremde Liste im Satz: nichts abhaken, auch nicht einen Teil.
            if finden(name).treffer.isEmpty, name.range(of: Self.vorsicht, options: .regularExpression) != nil {
                return "Ich habe nichts geändert. Nenne zum Abhaken bitte nur den Aufgabentitel."
            }
        }
        if aktion == "neu" || aktion == "um" {
            guard titelOK(neu), !liste.contains(where: { Self.norm($0.titel) == Self.norm(neu) }) else { return "Titel unzulässig oder schon vorhanden. Nichts geändert." }
        }
        if aktion == "neu" {
            guard liste.count < 250 else { return "Die Aufgabenliste ist voll." }
            let a = Eigenstand(platz: UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:""), titel:neu,status:"offen",tag:datum,uhr:zeit,version:"")
            setzen(a); zuletzt = [a.platz]
            return neu + " lokal angelegt." + (a.termin.isEmpty ? "" : " " + a.termin)
        }
        let namen = aktion == "fertig" && finden(name).treffer.isEmpty ? Self.einzeln(name) : [name]
        var aussagen = [String]()
        var geschrieben = false
        for roh in namen {
            let (n, treffer) = finden(roh)
            guard !treffer.isEmpty else {
                aussagen.append(Self.nurAllgemein(Self.norm(n)) ? "Mit „" + n + "“ allein ändere ich nichts. Nenne bitte den Aufgabentitel."
                                : n + " nicht gefunden.")
                continue
            }
            guard treffer.count == 1 else {
                if klaerung.isEmpty { klaerung = [aktion,n,neu,datum + (zeit.isEmpty ? "" : " " + zeit)] }
                aussagen.append("Welche Aufgabe meinst du mit „" + n + "“? " + treffer.map { liste[$0].titel }.joined(separator:", "))
                continue
            }
            var a = liste[treffer[0]]
            if aktion == "fertig", a.status == "fertig" {
                // Wiederholung: kein neuer Posten, keine neue Nummer. Nur sagen, wo der Haken steht.
                zuletzt.append(a.platz)
                let offen = abgleichSatz(a.platz)
                aussagen.append(a.titel + (offen == nil ? " ist schon erledigt." : " ist bereits lokal erledigt." +
                    (ausgang.contains { $0.ziel.platz == a.platz && $0.phase == "lokal" } ? "" : " " + offen!)))
                continue
            }
            guard !ausgang.contains(where: { $0.ziel.platz == a.platz && $0.phase != "lokal" }) else {
                aussagen.append(a.titel + " wartet auf Klärung."); continue
            }
            zuletzt.append(a.platz)
            guard ["offen","wartet"].contains(a.status) else {
                aussagen.append(a.titel + " kann gerade nicht geändert werden."); continue
            }
            if aktion == "um" { a.titel = neu; aussagen.append(neu + " lokal umbenannt.") }
            else if aktion == "tag" {
                a.tag = datum
                if !zeit.isEmpty { a.uhr = zeit }
                aussagen.append(a.titel + " lokal verschoben auf " + a.termin + ".")
            } else { a.status = "fertig"; aussagen.append(a.titel + " lokal erledigt.") }
            setzen(a)
            geschrieben = true
        }
        if !klaerung.isEmpty { aussagen.append(geschrieben ? "Antworte mit dem Titel." : "Antworte mit dem Titel. Ich habe noch nichts geändert.") }
        return aussagen.joined(separator:" ")
    }
}
