import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

protocol Heimleitung: Verbindung {
    func sendeHeim(_ nachricht: Nachricht, an ziel: Kopplung) async throws -> Data
}

enum Heimweg {
    static func wlan(verfuegbar: Bool, wifi: Bool, mobil: Bool, anders: Bool) -> Bool {
        verfuegbar && wifi && !mobil && !anders
    }

    static func anfrage(_ n: Nachricht, an peer: Kopplung) throws -> URLRequest {
        guard peer.heimWLAN == true, peer.erlaubt,
              let url = URL(string: "https://\(peer.adresse)/n"),
              let host = url.host, let port = url.port,
              peer.zielPasst(host:host, port:port, abdruck:peer.fingerabdruck)
        else { throw VerbindungsFehler.adresse }
        var r = URLRequest(url:url)
        r.httpMethod = "POST"
        r.httpBody = try JSONEncoder().encode(n)
        r.setValue("application/json",forHTTPHeaderField:"Content-Type")
        r.allowsCellularAccess = false
        r.timeoutInterval = NetzVerbindung.wartezeit(n)
        return r
    }

    static func antwort(_ r: URLResponse, fuer ziel: URL?) -> Bool {
        guard let ziel, let http = r as? HTTPURLResponse else { return false }
        return http.statusCode == 200 && http.url == ziel
    }
}

#if HEIMWLAN_PROBE && os(iOS)
import Network
import Security
import CryptoKit

extension NetzVerbindung: Heimleitung {
    func sendeHeim(_ nachricht: Nachricht, an ziel: Kopplung) async throws -> Data {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { throw URLError(.notConnectedToInternet) }
        #endif
        let r = try Heimweg.anfrage(nachricht, an:ziel)
        guard await WLANProbe.bereit() else { throw VerbindungsFehler.adresse }
        try Task.checkCancellation()
        let c = URLSessionConfiguration.ephemeral
        c.allowsCellularAccess = false
        c.waitsForConnectivity = false
        c.urlCredentialStorage = nil
        c.httpCookieStorage = nil
        c.urlCache = nil
        c.tlsMinimumSupportedProtocolVersion = .TLSv12
        let session = URLSession(configuration:c,delegate:HeimPin(ziel),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let (daten,antwort) = try await session.data(for:r)
        guard Heimweg.antwort(antwort,fuer:r.url), daten.count <= Self.grenze(nachricht)
        else { throw VerbindungsFehler.antwort }
        return daten
    }
}

// Vorprüfung des Standardpfads. Keine Garantie einer Schnittstellenbindung.
private enum WLANProbe {
    static func bereit() async -> Bool {
        let monitor = NWPathMonitor()
        let queue = DispatchQueue(label:"NovaHeimprobe")
        let stream = AsyncStream<Bool> { ergebnis in
            monitor.pathUpdateHandler = { pfad in
                ergebnis.yield(Heimweg.wlan(verfuegbar:pfad.status == .satisfied,
                    wifi:pfad.usesInterfaceType(.wifi), mobil:pfad.usesInterfaceType(.cellular),
                    anders:pfad.usesInterfaceType(.other) || pfad.usesInterfaceType(.wiredEthernet)))
                ergebnis.finish()
            }
            queue.asyncAfter(deadline:.now()+2) { ergebnis.finish() }
            monitor.start(queue:queue)
        }
        defer { monitor.cancel() }
        for await wert in stream { return wert }
        return false
    }
}

final class HeimPin: NSObject, URLSessionTaskDelegate {
    private let peer: Kopplung
    init(_ ziel: Kopplung) { peer = ziel }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let raum = challenge.protectionSpace
        guard raum.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              !raum.isProxy(), raum.protocol == "https", challenge.previousFailureCount == 0,
              let trust = raum.serverTrust,
              let kette = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let blatt = kette.first, peer.heimWLAN == true,
              peer.zielPasst(host:raum.host, port:raum.port,
                             abdruck:Hex.text(SHA256.hash(data:SecCertificateCopyData(blatt) as Data)))
        else { completionHandler(.cancelAuthenticationChallenge,nil); return }
        completionHandler(.useCredential, URLCredential(trust:trust))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        completionHandler(.cancelAuthenticationChallenge,nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
