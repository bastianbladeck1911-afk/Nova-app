import Foundation

/// Gemeinsame Datei für Dorf und Staub. Nur fehlende Dateien gelten als leer.
final class Spielstand {
    private static let zugriff = NSLock()
    private let datei: URL?
    private let alt: URL?
    init(datei: URL? = nil, alt: URL? = nil) {

        if let datei { self.alt = alt; self.datei = datei; return }
        let ordner = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        self.alt = ordner?.appendingPathComponent("spielstand.json")
        self.datei = ordner?.appendingPathComponent("spielstand-mond.json")
    }

    // Nur ein echter Dateifehlt-Fehler erlaubt den Rückgriff auf den Altbestand.
    private func lesen(_ ort: URL, migration: Bool = false) throws -> [String:String] {
        do { return try JSONDecoder().decode([String:String].self, from: Data(contentsOf: ort)) }
        catch let fehler as CocoaError where fehler.code == .fileReadNoSuchFile {
            if migration, let alt { return try lesen(alt) }
            return [:]
        }
    }

    /// Die erste Änderung einer bestehenden Datei erhält eine unveränderte Rückkopie.
    @discardableResult
    func setzen(_ schluessel: String, _ wert: String?) -> Bool {
        guard let datei, schluessel.hasPrefix("lichterdorf."), schluessel.count <= 64,
              (wert?.utf8.count ?? 0) <= 4_000_000 else { return false }
        Self.zugriff.lock()
        defer { Self.zugriff.unlock() }
        do {
            var liste = try lesen(datei, migration:true)
            if liste[schluessel] == wert && (alt == nil || FileManager.default.fileExists(atPath:datei.path)) { return true }
            let sicherung = datei.appendingPathExtension("vor-staub")
            let fm = FileManager.default
            if !liste.isEmpty && fm.fileExists(atPath:datei.path) && !fm.fileExists(atPath:sicherung.path) {
                try fm.copyItem(at:datei,to:sicherung)
                guard try lesen(sicherung) == liste else { return false }
            }
            liste[schluessel] = wert
            try JSONEncoder().encode(liste).write(to:datei,options:.atomic)
            return try lesen(datei) == liste
        } catch { return false }
    }

    func snapshot() -> String? {
        Self.zugriff.lock()
        defer { Self.zugriff.unlock() }
        guard let datei, let liste = try? lesen(datei, migration:true),
              let daten = try? JSONEncoder().encode(liste) else { return nil }
        return String(data:daten,encoding:.utf8)
    }

    func alsJSON() -> String { snapshot() ?? "{}" }
}
