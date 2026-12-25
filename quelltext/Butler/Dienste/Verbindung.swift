// Der Weg zu Nova auf dem Mini-PC (Auftrag 025). Die einzige Datei der App, die ins Netz geht.
// Sie kennt keine Adresse: Wohin es geht und welcher Schlüssel dort gelten muss, kommt beim Koppeln aus dem Bild am
// Monitor. Erreichbar ist der Mini-PC nur im privaten Netz (Tailscale). Ist es aus, gibt es keinen Ersatzweg.
// Verschlüsselt ist doppelt: außen das private Netz, innen der eigene Schlüssel des Dienstes. Die App redet nur
// weiter, wenn der Fingerabdruck dieses Schlüssels genau der gemerkte ist; den üblichen Listen des iPhones vertraut
// sie hier nicht. Sie folgt keiner Weiterleitung, speichert nichts zwischen und schreibt kein Protokoll.
// UNGEPRÜFT: ob das iPhone eine Verbindung zu einer Adresse ohne öffentlichen Namen so zulässt (Frage U4).
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import CryptoKit
import Security

enum VerbindungsFehler: Error {
    case adresse
    case antwort
}

protocol Verbindung {
    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data
}

struct NetzVerbindung: Verbindung {
    /// Die Antwort von Nova darf dauern (sie denkt nach), aber nicht ewig.
    static let warten: TimeInterval = 130
    static let antwortHoechstens = 400_000
    private struct Zweck: Decodable { let art: NachrichtArt }

    // Ein nicht antwortendes Haus darf die Schalter nicht so lange blockieren wie eine Chatantwort.
    static func wartezeit(_ nachricht: Nachricht) -> TimeInterval {
        guard let zweck = try? JSONDecoder().decode(Zweck.self, from: Data(nachricht.koerper.utf8)) else {
            return warten
        }
        switch zweck.art {
        case .hausHolen: return 6
        case .hausSchalten: return 10
        default: return warten
        }
    }

    // Nur ein selbst gesendeter Vorlesewunsch erlaubt eine größere Tonantwort.
    static func grenze(_ nachricht: Nachricht) -> Int {
        let zweck = try? JSONDecoder().decode(Zweck.self, from: Data(nachricht.koerper.utf8))
        return zweck?.art == .basisVorlesen ? 13_200_000 : antwortHoechstens
    }

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { throw URLError(.notConnectedToInternet) }
        #endif
        guard Koppelbild.istAdresse(adresse), let ziel = URL(string: "https://\(adresse)/n") else {
            throw VerbindungsFehler.adresse
        }
        var anfrage = URLRequest(url: ziel)
        anfrage.httpMethod = "POST"
        anfrage.httpBody = try JSONEncoder().encode(nachricht)
        anfrage.timeoutInterval = NetzVerbindung.wartezeit(nachricht)
        anfrage.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let (daten, antwort) = try await Sitzungen.fuer(fingerabdruck).data(for: anfrage)
        guard (antwort as? HTTPURLResponse)?.statusCode == 200, daten.count <= NetzVerbindung.grenze(nachricht) else {
            throw VerbindungsFehler.antwort
        }
        return daten
    }
}

/// Eine Sitzung je Fingerabdruck, wiederverwendet: So muss die Verschlüsselung nicht bei jedem Tipp neu aufgebaut
/// werden. Jede Sitzung prüft weiter nur ihren einen Fingerabdruck.
private enum Sitzungen {
    private static let reihe = DispatchQueue(label: "nova.sitzungen")
    nonisolated(unsafe) private static var offen: [String: URLSession] = [:]

    static func fuer(_ fingerabdruck: String) -> URLSession {
        reihe.sync { suchen(fingerabdruck) }
    }

    private static func suchen(_ fingerabdruck: String) -> URLSession {
        if let da = offen[fingerabdruck] { return da }
        let rahmen = URLSessionConfiguration.ephemeral          // nichts auf die Platte, kein Zwischenspeicher
        rahmen.urlCache = nil
        rahmen.httpCookieStorage = nil
        rahmen.timeoutIntervalForRequest = NetzVerbindung.warten
        let neu = URLSession(configuration: rahmen, delegate: Waechter(fingerabdruck: fingerabdruck), delegateQueue: nil)
        offen[fingerabdruck] = neu
        return neu
    }
}

/// Prüft den Schlüssel der Gegenseite: Nur der beim Koppeln gemerkte Fingerabdruck gilt. Keine Weiterleitungen.
final class Waechter: NSObject, URLSessionDelegate, URLSessionTaskDelegate {
    private let fingerabdruck: String

    init(fingerabdruck: String) {
        self.fingerabdruck = fingerabdruck
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        // „serverTrust“ gibt es nur bei der Frage nach dem Schlüssel der Gegenseite. Jede andere Frage wird abgelehnt.
        guard let vertrauen = challenge.protectionSpace.serverTrust,
              let kette = SecTrustCopyCertificateChain(vertrauen) as? [SecCertificate],
              let blatt = kette.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let abdruck = Hex.text(SHA256.hash(data: SecCertificateCopyData(blatt) as Data))
        guard Koppelbild.istHex(fingerabdruck, laenge: 64), abdruck == fingerabdruck else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: vertrauen))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)                                   // nie woandershin
    }
}
