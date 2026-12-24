// Die zwei Schlüsselpaare des Geräts im geschützten Chip des iPhones (Auftrag 025).
// Der geheime Teil entsteht im Chip und verlässt ihn nie, auch nicht in eine Sicherung. Nach außen geht nur der
// öffentliche Teil (beim Koppeln) und je Nachricht eine Unterschrift.
//   „geraet“   unterschreibt gewöhnliche Nachrichten, sobald das iPhone entsperrt ist.
//   „freigabe“ lässt sich nur mit Face ID benutzen (kein Zahlencode als Ersatz) und wird ungültig, sobald am iPhone
//              ein anderes Gesicht angelernt wird.
// UNGEPRÜFT am Gerät: Diese Aufrufe sind das Wissen des Planers über Apple. Ob Face ID genau so erzwungen wird,
// zeigt erst die Probe am iPhone (Frage R4 an die Recherche).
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
        Data("nova.schluessel.\(art.rawValue)".utf8)
    }

    /// Legt ein neues Schlüsselpaar an und gibt den öffentlichen Teil als Hex-Text zurück (65 Bytes, 130 Zeichen).
    /// Ein älteres Paar derselben Art wird vorher entfernt: Es gilt immer nur eine Kopplung.
    static func anlegen(_ art: SchluesselArt) throws -> String {
        entfernen(art)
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
              let daten = SecKeyCopyExternalRepresentation(oeffentlich, nil) as Data?,
              daten.count == 65 else {
            throw SchluesselFehler.anlegen
        }
        return Hex.text(daten)
    }

    /// Entfernt das Schlüsselpaar dieser Art vom iPhone (beim Entkoppeln und vor einem neuen Koppeln).
    static func entfernen(_ art: SchluesselArt) {
        let suche: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: marke(art),
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
        ]
        SecItemDelete(suche as CFDictionary)
    }

    /// Unterschreibt genau diesen Text und gibt die Unterschrift als Hex-Text zurück.
    /// Beim Freigabe-Schlüssel fragt das iPhone dabei von selbst nach Face ID; „anzeige“ steht dann im Fenster.
    /// Nicht auf dem Faden der Oberfläche aufrufen: Das Warten auf Face ID würde sie anhalten.
    static func unterschreiben(_ text: String, mit art: SchluesselArt, anzeige: String,
                               kontext: LAContext = LAContext()) throws -> String {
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
        return Hex.text(unterschrift)
    }
}

/// Merkt sich die Kopplung (wo Nova wohnt, Fingerabdruck, Kennung, laufende Nummer) im Schlüsselbund des iPhones:
/// nur auf diesem Gerät, nicht in einer Sicherung. Kein Geheimnis darunter, aber auch nichts für fremde Augen.
enum Merker {
    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    // Ausschließlich fiktive Prüf-Kopplung im unsignierten Simulatorprozess.
    static var probe: Kopplung?
    #endif
    private static let suche: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "nova.kopplung",
        kSecAttrAccount as String: "kopplung",
    ]

    static func lesen() -> Kopplung? {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        if let probe { return probe }
        #endif
        var frage = suche
        frage[kSecReturnData as String] = true
        var fund: CFTypeRef?
        guard SecItemCopyMatching(frage as CFDictionary, &fund) == errSecSuccess, let daten = fund as? Data else { return nil }
        return try? JSONDecoder().decode(Kopplung.self, from: daten)
    }

    static func schreiben(_ kopplung: Kopplung) {
        guard let daten = try? JSONEncoder().encode(kopplung) else { return }
        SecItemDelete(suche as CFDictionary)
        var eintrag = suche
        eintrag[kSecValueData as String] = daten
        eintrag[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(eintrag as CFDictionary, nil)
    }

    static func entfernen() {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        if probe != nil { probe = nil; return }
        #endif
        SecItemDelete(suche as CFDictionary)
    }
}
