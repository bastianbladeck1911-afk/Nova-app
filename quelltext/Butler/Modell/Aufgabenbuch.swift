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
    mutating func laden(_ neu: MeineBasis) throws {
        guard neu.aufgabenVersion == 1, let nr = neu.folgeAufgaben, nr >= revision else { throw Fehler.ablage }
        var frisch = try neu.aufgaben.map { a -> Eigenstand in
            guard let version = a.fassung, !version.isEmpty else { throw Fehler.ablage }
            return Eigenstand(platz: a.platz, titel: a.titel, status: a.status, tag: a.tag ?? "", uhr: a.uhr ?? "", version: version)
        }
        guard Set(frisch.map(\.platz)).count == frisch.count else { throw Fehler.ablage }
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
        s.folding(options: [.caseInsensitive], locale: Locale(identifier: "de_DE"))
    }
    private func suchen(_ name: String) -> [Int] {
        let n = Self.norm(name)
        let moeglich = liste.indices.filter { liste[$0].status != "archiv" }
        let genau = moeglich.filter { Self.norm(liste[$0].titel) == n }
        return genau.isEmpty ? moeglich.filter { Self.norm(liste[$0].titel).hasPrefix(n + " ") } : genau
    }
    private mutating func setzen(_ a: Eigenstand) {
        liste.removeAll { $0.platz == a.platz }
        liste.append(a)
        ausgang.removeAll { $0.ziel.platz == a.platz }
        ausgang.append(Aenderung(ziel: a))
    }
    mutating func bearbeiten(_ roh: String, jetzt: Date) -> String? {
        let text = roh.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        func teile(_ muster: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: "(?i)^" + muster + "$"),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex...,in: text)) else { return nil }
            return (1..<m.numberOfRanges).map { i in
                Range(m.range(at:i),in:text).map { String(text[$0]) } ?? ""
            }
        }
        if teile("(?:schon )?abgehakt") != nil {
            let zeilen = zuletzt.compactMap { id in liste.first { $0.platz == id } }
            guard !zeilen.isEmpty, zeilen.count == zuletzt.count else { return "Welche Aufgabe meinst du?" }
            return zeilen.map { $0.titel + ($0.status == "fertig" ? " ist lokal erledigt." : " ist hier nicht erledigt.") }.joined(separator:" ")
        }
        var name = "", neu = "", datum = "", zeit = ""
        var aktion = "fertig"
        if !klaerung.isEmpty {
            let auswahl = klaerung
            klaerung = []
            guard auswahl.count == 4, suchen(text).count == 1,
                  suchen(auswahl[1]).contains(suchen(text)[0]) else { return "Nichts geändert. Bitte nenne den Auftrag erneut." }
            aktion = auswahl[0]; name = text; neu = auswahl[2]; datum = auswahl[3]
            if let t = datum.split(separator:" ").last, t.contains(":") { zeit = String(t); datum = String(datum.prefix(10)) }
        } else if let x = teile(#"(.+?) (?:ist|sind) (?:erledigt|fertig|abgehakt)"#)
                    ?? teile(#"(.+?) (?:kannst du )?abhaken"#)
                    ?? teile(#"hake? (?:bitte )?(?:meine )?(?:aufgabe )?(.+?) ab"#) {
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
        } else { return nil }
        zuletzt = []
        if aktion == "neu" || aktion == "um" {
            guard titelOK(neu), !liste.contains(where: { Self.norm($0.titel) == Self.norm(neu) }) else { return "Titel unzulässig oder schon vorhanden. Nichts geändert." }
        }
        if aktion == "neu" {
            guard liste.count < 250 else { return "Die Aufgabenliste ist voll." }
            let a = Eigenstand(platz: UUID().uuidString.lowercased().replacingOccurrences(of:"-",with:""), titel:neu,status:"offen",tag:datum,uhr:zeit,version:"")
            setzen(a); zuletzt = [a.platz]
            return neu + " lokal angelegt." + (a.termin.isEmpty ? "" : " " + a.termin)
        }
        let namen = aktion == "fertig" && suchen(name).isEmpty ? name.components(separatedBy:" und ") : [name]
        var aussagen = [String]()
        for n in namen {
            let treffer = suchen(n)
            guard !treffer.isEmpty else { aussagen.append(n + " nicht gefunden."); continue }
            guard treffer.count == 1 else {
                if klaerung.isEmpty { klaerung = [aktion,n,neu,datum + (zeit.isEmpty ? "" : " " + zeit)] }
                aussagen.append("Welche Aufgabe meinst du mit „" + n + "“? " + treffer.map { liste[$0].titel }.joined(separator:", "))
                continue
            }
            var a = liste[treffer[0]]
            guard !ausgang.contains(where: { $0.ziel.platz == a.platz && $0.phase != "lokal" }) else {
                aussagen.append(a.titel + " wartet auf Klärung."); continue
            }
            zuletzt.append(a.platz)
            guard ["offen","wartet"].contains(a.status) else {
                aussagen.append(a.titel + (a.status == "fertig" ? " ist bereits lokal erledigt." : " kann gerade nicht geändert werden.")); continue
            }
            if aktion == "um" { a.titel = neu; aussagen.append(neu + " lokal umbenannt.") }
            else if aktion == "tag" {
                a.tag = datum
                if !zeit.isEmpty { a.uhr = zeit }
                aussagen.append(a.titel + " lokal verschoben auf " + a.termin + ".")
            } else { a.status = "fertig"; aussagen.append(a.titel + " lokal erledigt.") }
            setzen(a)
        }
        return aussagen.joined(separator:" ")
    }
}
