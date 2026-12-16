import Foundation

/// Spielstand als Datei im App-Ordner (Application Support/spielstand.json), zusätzlich zu localStorage im WebView.
/// Inhalt: die zwei Speicherplätze des Spiels (Schlüssel -> Text mit Prüfsumme), so wie index.html sie schreibt.
/// Das Spiel entscheidet beim Laden selbst, welche Fassung gültig und neuer ist.
final class Spielstand {
    private let datei: URL?
    private var plaetze: [String: String] = [:]

    init() {
        let ordner = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        datei = ordner?.appendingPathComponent("spielstand.json")
        if let datei = datei,
           let daten = try? Data(contentsOf: datei),
           let liste = try? JSONSerialization.jsonObject(with: daten) as? [String: String] {
            plaetze = liste
        }
    }

    /// Setzt oder löscht (wert == nil) einen Platz und schreibt die Datei sofort (atomar: nie halb geschrieben).
    func setzen(_ schluessel: String, _ wert: String?) {
        guard schluessel.hasPrefix("lichterdorf."), schluessel.count <= 64 else { return }
        if let wert = wert {
            guard wert.utf8.count <= 4_000_000 else { return }
            plaetze[schluessel] = wert
        } else {
            plaetze.removeValue(forKey: schluessel)
        }
        guard let datei = datei, let daten = try? JSONSerialization.data(withJSONObject: plaetze) else { return }
        try? daten.write(to: datei, options: [.atomic])
    }

    /// Alle Plätze als JSON-Objekt (wird beim Seitenstart als window.APP_SPEICHER eingesetzt).
    func alsJSON() -> String {
        guard let daten = try? JSONSerialization.data(withJSONObject: plaetze),
              let text = String(data: daten, encoding: .utf8) else { return "{}" }
        return text
    }
}
