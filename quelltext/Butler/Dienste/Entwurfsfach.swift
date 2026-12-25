import Foundation
import Security
import CryptoKit

/// Nur der aktuelle, noch nicht abgeschickte Entwurf dieser Kopplung.
/// Kein Protokoll, keine Cloud-Synchronisierung und kein automatisches Absenden.
struct Schreibstand: Codable, Equatable {
    let chat: String
    let gedanken: String
    let karte: Entwurf
    var pruefung: ChatPruefung? = nil
    var einwurf: String? = nil
    var leer: Bool {
        (einwurf ?? "").isEmpty && pruefung == nil && chat.isEmpty && gedanken.isEmpty && karte.punkte.isEmpty && karte.platz.isEmpty &&
        karte.frage.isEmpty && karte.ursprung.isEmpty
    }
}

/// Nur ein Vergleichswert im geschützten Entwurfsfach. Kein zweiter Gesprächsverlauf.
struct ChatPruefung: Codable, Equatable {
    let vergleich: Data
    let nach: Int
    let beginn: Int?
    let vorgang: String?

    init(text: String, nach: Int, jetzt: Date = Date(), vorgang: String? = nil) {
        self.vorgang = vorgang
        beginn = Int(jetzt.timeIntervalSince1970)
        vergleich = Self.wert(text)
        self.nach = nach
    }

    private static func wert(_ text: String) -> Data {
        let kurz = Gespraech.bereinigt(text).precomposedStringWithCanonicalMapping
        return Data(SHA256.hash(data: Data(kurz.utf8)))
    }

    func betrifft(_ text: String) -> Bool { vergleich == Self.wert(text) }

    func passendeAntwort(_ beitraege: [Beitrag]) -> Bool {
        if let vorgang {
            let paar = beitraege.filter { $0.vorgang == vorgang }
            return paar.count == 2 && paar[0].wer == "nutzer" && betrifft(paar[0].text)
                && paar[1].vonNova && paar[1].nr > paar[0].nr
        }
        // Nur Übergang für ältere Server ohne zugeordnete Gesprächsbeiträge.
        return zip(beitraege, beitraege.dropFirst()).contains { eintrag, antwort in
            if nach == 0 {
                guard let beginn, (-2.0...60.0).contains(Double(eintrag.zeit) - Double(beginn)) else { return false }
            }
            return eintrag.nr > nach && eintrag.wer == "nutzer" && betrifft(eintrag.text)
                && antwort.vonNova && antwort.nr > eintrag.nr && antwort.nr - 1 == eintrag.nr
        }
    }
}

enum Entwurfsfach {
    private static func suche(_ geraet: String) -> [String: Any] {
        let konto = SHA256.hash(data: Data(geraet.utf8)).map { String(format: "%02x", $0) }.joined()
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "Nova-Entwurfsfach",
                kSecAttrAccount as String: konto,
                kSecAttrSynchronizable as String: false]
    }

    static func lesen(_ geraet: String) throws -> Schreibstand? {
        var anfrage = suche(geraet)
        anfrage[kSecReturnData as String] = true
        anfrage[kSecMatchLimit as String] = kSecMatchLimitOne
        var gefunden: CFTypeRef?
        let status = SecItemCopyMatching(anfrage as CFDictionary, &gefunden)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let daten = gefunden as? Data else { throw CocoaError(.fileReadNoPermission) }
        return try JSONDecoder().decode(Schreibstand.self, from: daten)
    }

    static func sichern(_ stand: Schreibstand, fuer geraet: String) throws {
        let anfrage = suche(geraet)
        let daten = try JSONEncoder().encode(stand)
        let update = [kSecValueData as String: daten]
        let status = SecItemUpdate(anfrage as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            if stand.leer { return }
            var neu = anfrage
            neu[kSecValueData as String] = daten
            neu[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(neu as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
        } else if status != errSecSuccess { throw CocoaError(.fileWriteUnknown) }
    }
}