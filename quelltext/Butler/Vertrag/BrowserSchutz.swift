import Foundation

/// Unbekannte und frühere Eingabewege werden schon vor dem Verpacken verworfen.
enum BrowserSchutz {
    @MainActor static func senden(_ eingabe: BrowserEingabe,
                                  ueber: (BrowserEingabe) async -> Bool) async -> Bool {
        guard erlaubt(eingabe.was, text: eingabe.text),
              eingabe.was == "taste" ? ["Tab", "Enter", "Backspace", "Escape", "ArrowUp", "ArrowDown"].contains(eingabe.taste) : eingabe.taste.isEmpty else { return false }
        if eingabe.was == "feldtext" {
            let frage = BrowserEingabe(was: "feld_pruefen", x: 0, y: 0, text: "", taste: "")
            guard await ueber(frage), !Task.isCancelled else { return false }
        }
        return await ueber(eingabe)
    }

    static func erlaubt(_ art: String, text: String) -> Bool {
        guard text.count <= 300, !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return false }
        switch art {
        case "gehe", "tab_neu":
            let ziel = URLComponents(string: text)
            return !text.isEmpty && ziel?.user == nil && ziel?.password == nil && !text.contains("@")
        case "feldtext": return !text.isEmpty
        case "feld_pruefen", "klick", "taste", "scroll", "tab_vor", "tab_zu": return text.isEmpty
        default: return false
        }
    }
}
