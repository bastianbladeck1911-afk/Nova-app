import Foundation

/// Unbekannte und frühere Eingabewege werden schon vor dem Verpacken verworfen.
///
/// Runde 3: Freier Text in ein Feld der Seite ist abgeschaltet. Weder App noch Nova-Server können verlässlich
/// belegen, in welches Feld welcher Seite ein Text ginge. Ein Wortmuster über Feldnamen ist kein Schutz.
/// Damit verlässt auch kein Kennwort (getippt oder von iOS vorgeschlagen) das iPhone als gewöhnlicher Feldtext.
enum BrowserSchutz {
    /// Alles, was die Fernbedienung noch sendet. „gehe“ und „tab_neu“ tragen ein Ziel, sonst ist der Text leer.
    static let arten: Set<String> = ["klick", "taste", "scroll", "gehe", "tab_neu", "tab_vor", "tab_zu"]
    static let tasten: Set<String> = ["Tab", "Enter", "Backspace", "Escape", "ArrowUp", "ArrowDown"]

    static let textAus = "Text tippen ist in der Fernbedienung abgeschaltet. Nova kann nicht sicher erkennen, in welches Feld welcher Seite ein Text ginge. So könnte ein Kennwort an der falschen Stelle landen."
    static let textWeg = "Suchen und Seiten öffnen geht über die Leiste oben. Anmelden und Formulare füllst du direkt am Nova-Server aus."
    static let leisteHinweis = "Nur Seitenname, Adresse oder Suchwort, keine Zugangsdaten. Die Eingabe geht an den Nova-Server und bei einer Suche an die Suchmaschine."

    @MainActor static func senden(_ eingabe: BrowserEingabe,
                                  ueber: (BrowserEingabe) async -> Bool) async -> Bool {
        guard erlaubt(eingabe.was, text: eingabe.text),
              eingabe.was == "taste" ? tasten.contains(eingabe.taste) : eingabe.taste.isEmpty else { return false }
        return await ueber(eingabe)
    }

    static func erlaubt(_ art: String, text: String) -> Bool {
        guard arten.contains(art), text.count <= 300,
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return false }
        switch art {
        case "gehe", "tab_neu":
            let ziel = URLComponents(string: text)
            return !text.isEmpty && ziel?.user == nil && ziel?.password == nil && !text.contains("@")
        default: return text.isEmpty
        }
    }
}
