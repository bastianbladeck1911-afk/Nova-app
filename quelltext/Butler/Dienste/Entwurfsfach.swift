import Foundation
import Security
import CryptoKit

/// Nur der aktuelle, noch nicht abgeschickte Entwurf dieser Kopplung.
/// Kein Protokoll, keine Cloud-Synchronisierung und kein automatisches Absenden.
struct Schreibstand: Codable, Equatable {
    let chat: String
    let gedanken: String
    let karte: Entwurf
    var leer: Bool {
        chat.isEmpty && gedanken.isEmpty && karte.punkte.isEmpty && karte.platz.isEmpty &&
        karte.frage.isEmpty && karte.ursprung.isEmpty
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