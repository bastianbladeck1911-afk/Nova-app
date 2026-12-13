// Die zwei Schlüsselpaare des Geräts im geschützten Chip des iPhones (Auftrag 006).
// ENTWURF, ungebaut und ungeprüft (Frage R4 an die Recherche): ob Face ID so sicher erzwungen wird, muss am Gerät bewiesen werden.
// Der geheime Teil verlässt das iPhone nie. Nach außen geht nur der öffentliche Teil.
import Foundation
import LocalAuthentication
import Security

enum SchluesselFehler: Error {
    case anlegen
    case fehlt
    case unterschrift
}

enum Schluesselbund {
    private static func marke(_ art: SchluesselArt) -> Data {
        Data("butler.schluessel.\(art.rawValue)".utf8)
    }

    /// Legt ein Schlüsselpaar an und gibt den öffentlichen Teil zurück.
    /// „freigabe“ lässt sich nur mit Face ID benutzen (kein Zahlencode als Ersatz) und wird ungültig,
    /// sobald am iPhone ein anderes Gesicht angelernt wird.
    static func anlegen(_ art: SchluesselArt) throws -> Data {
        let schutz: SecAccessControlCreateFlags = art == .freigabe ? [.privateKeyUsage, .biometryCurrentSet] : [.privateKeyUsage]
        guard let zugriff = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, schutz, nil) else {
            throw SchluesselFehler.anlegen
        }
        let geheimerTeil: [String: Any] = [
            kSecAttrIsPermanent as String: true,
            kSecAttrApplicationTag as String: marke(art),
            kSecAttrAccessControl as String: zugriff,
        ]
        let angaben: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
            kSecPrivateKeyAttrs as String: geheimerTeil,
        ]
        guard let geheim = SecKeyCreateRandomKey(angaben as CFDictionary, nil),
              let oeffentlich = SecKeyCopyPublicKey(geheim),
              let daten = SecKeyCopyExternalRepresentation(oeffentlich, nil) as Data? else {
            throw SchluesselFehler.anlegen
        }
        return daten
    }

    /// Unterschreibt genau diesen Text. Beim Freigabe-Schlüssel fragt das iPhone dabei von selbst nach Face ID.
    static func unterschreiben(_ text: String, mit art: SchluesselArt, anzeige: String) throws -> Data {
        let kontext = LAContext()
        kontext.localizedReason = anzeige
        let suche: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: marke(art),
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecReturnRef as String: true,
            kSecUseAuthenticationContext as String: kontext,
        ]
        var fund: CFTypeRef?
        guard SecItemCopyMatching(suche as CFDictionary, &fund) == errSecSuccess, let fund else {
            throw SchluesselFehler.fehlt
        }
        let geheim = fund as! SecKey
        guard let unterschrift = SecKeyCreateSignature(geheim, .ecdsaSignatureMessageX962SHA256, Data(text.utf8) as CFData, nil) as Data? else {
            throw SchluesselFehler.unterschrift
        }
        return unterschrift
    }
}
