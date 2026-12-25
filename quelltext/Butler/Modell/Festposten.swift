import Foundation

/// Lokaler Listenposten. Die ursprüngliche Schreibweise bleibt für den Editor erhalten.
/// Mengen werden exakt in Hundertsteln verglichen, ohne Umrechnung zwischen Einheiten.
struct Festposten: Codable, Equatable {
    var fest = ""
    var jahr = String(Calendar(identifier: .gregorian).component(.year, from: Date()))
    var artikel = ""
    var einheit = ""
    var menge = ""

    private static func schluessel(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
    }

    private static func ziffern(_ wert: String) -> Bool {
        !wert.isEmpty && wert.utf8.allSatisfy { (48...57).contains($0) }
    }

    private var jahrgang: Int? {
        let text = jahr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count == 4, Self.ziffern(text), let zahl = Int(text), zahl >= 1900 else { return nil }
        return zahl
    }

    private var hundertstel: Int64? {
        let text = menge.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 12 else { return nil }
        let teile = text.replacingOccurrences(of: ",", with: ".")
            .components(separatedBy: ".")
        guard teile.count <= 2, teile[0].count <= 9, Self.ziffern(teile[0]),
              let ganz = Int64(teile[0]) else { return nil }
        var wert = ganz * 100
        if teile.count == 2 {
            let rest = teile[1]
            guard rest.count <= 2, Self.ziffern(rest), let anteil = Int64(rest) else { return nil }
            wert += rest.count == 1 ? anteil * 10 : anteil
        }
        return wert > 0 ? wert : nil
    }

    private var vollstaendig: Bool {
        fest.count <= 80 && artikel.count <= 80 && einheit.count <= 24 &&
            [fest, artikel, einheit].allSatisfy { !Self.schluessel($0).isEmpty } && jahrgang != nil
    }

    var gueltig: Bool { vollstaendig && hundertstel != nil }

    private func alsText(_ wert: Int64) -> String {
        let rest = wert % 100
        let ganz = String(wert / 100)
        let nachkomma: String
        if rest == 0 { nachkomma = "" }
        else if rest % 10 == 0 { nachkomma = ",\(rest / 10)" }
        else if rest < 10 { nachkomma = ",0\(rest)" }
        else { nachkomma = ",\(rest)" }
        return ganz + nachkomma + " " + einheit.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Die Menge des letzten passenden Festes ist schon vor Eingabe der neuen Menge sichtbar.
    /// Beim Bearbeiten eines alten Postens darf seine Vorversion nicht als Vergleich dienen.
    func wertVergleich(in plan: Tagesplan, ohne id: UUID? = nil) -> String? {
        guard vollstaendig, let neu = jahrgang else { return nil }
        let name = Self.schluessel(fest)
        let ware = Self.schluessel(artikel)
        let mass = Self.schluessel(einheit)
        var vorher = 0
        var summe: Int64 = 0
        var anzahl = 0

        for a in plan.punkte where a.fertig && a.abgelegt != true && a.id != id {
            guard let alt = a.festposten, a.projekt == .jugendclub,
                  let vorjahr = alt.jahrgang, vorjahr < neu, vorjahr >= vorher,
                  Self.schluessel(alt.fest) == name, Self.schluessel(alt.artikel) == ware,
                  Self.schluessel(alt.einheit) == mass, let wert = alt.hundertstel else { continue }
            if vorjahr > vorher {
                vorher = vorjahr
                summe = 0
                anzahl = 0
            }
            let (gesamt, ueberlauf) = summe.addingReportingOverflow(wert)
            guard !ueberlauf else { return nil }
            summe = gesamt
            anzahl += 1
        }
        guard anzahl > 0 else { return nil }
        var text = "\(vorher) · " + alsText(summe)
        if anzahl > 1 { text += " aus \(anzahl) Posten" }
        guard let aktuell = hundertstel else { return text }
        let unterschied = aktuell - summe
        if unterschied == 0 { return text + " · gleiche Menge" }
        return text + " · " + alsText(abs(unterschied)) + (unterschied > 0 ? " mehr" : " weniger")
    }
}
