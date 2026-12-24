import Foundation
import AuthenticationServices
import CryptoKit
import UIKit

/// Nur vom signierten App-Bau bereitgestellte, öffentliche Anmeldedaten.
/// Kein Geheimnis und kein frei eingebbares Verbindungsziel in der App.
struct Postprofil: Decodable {
    let anwendung: String
    let rueckkehr: String
    let anmelden: URL
    let tauschen: URL
    let basis: URL
    let lesen: String

    static func gueltigesZiel(_ url: URL) -> Bool {
        guard let teile = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        guard teile.scheme == "https", let host = teile.host, !host.isEmpty else { return false }
        guard teile.user == nil, teile.password == nil, teile.port == nil else { return false }
        return teile.query == nil && teile.fragment == nil
    }

    static func ausPaket(_ quelle: PostQuelle) -> Self? {
        guard let ort = Bundle.main.url(forResource: quelle.rawValue + "Anmeldung", withExtension: "plist"),
              let inhalt = try? Data(contentsOf: ort),
              let p = try? PropertyListDecoder().decode(Self.self, from: inhalt) else { return nil }
        guard !p.anwendung.isEmpty, let callback = URLComponents(string: p.rueckkehr),
              let scheme = callback.scheme, !["http", "https", "file"].contains(scheme.lowercased()),
              callback.query == nil, callback.fragment == nil else { return nil }
        guard gueltigesZiel(p.anmelden), gueltigesZiel(p.tauschen), gueltigesZiel(p.basis) else { return nil }
        guard !p.lesen.contains(where: { $0.isWhitespace }), !p.lesen.contains(",") else { return nil }
        switch quelle {
        case .gmail: guard p.lesen.hasSuffix("/auth/gmail.readonly") else { return nil }
        case .outlook: guard p.lesen == "Mail.Read" else { return nil }
        }
        return p
    }
}

private final class PostUmleitung: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

private final class PostTransport {
    private let netz: URLSession
    init() {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.urlCredentialStorage = nil
        c.timeoutIntervalForRequest = 18
        c.timeoutIntervalForResource = 35
        netz = URLSession(configuration: c, delegate: PostUmleitung(), delegateQueue: nil)
    }
    deinit { netz.invalidateAndCancel() }

    func abruf(_ anfrage: URLRequest, grenze: Int) async throws -> Data {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { throw PostFehler.gesperrt }
        #endif
        guard anfrage.url?.scheme == "https" else { throw PostFehler.gesperrt }
        let (strom, antwort) = try await netz.bytes(for: anfrage)
        guard let http = antwort as? HTTPURLResponse, http.statusCode == 200,
              http.url == anfrage.url else { throw PostFehler.abgelaufen }
        var daten = Data()
        for try await byte in strom {
            if daten.count >= grenze { throw PostFehler.zuGross }
            daten.append(byte)
        }
        return daten
    }
}

/// Die Sitzung gilt nur bis zur Sperre der App oder bis zum Ablauf beim Anbieter.
@MainActor
final class PostAnmeldung: NSObject, ASWebAuthenticationPresentationContextProviding, ObservableObject {
    private var dialog: ASWebAuthenticationSession?
    private weak var fenster: UIWindow?
    private var vorgang = UUID()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        fenster ?? ASPresentationAnchor()
    }

    func abbrechen() {
        vorgang = UUID()
        dialog?.cancel()
        dialog = nil
    }

    private func kodiert(_ wert: Data) -> String {
        wert.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    func starten(_ quelle: PostQuelle) async throws -> PostLeser {
        #if DEBUG && APP_TESTS && targetEnvironment(simulator)
        guard !SimulatorNetzsperre.aktiv else { throw PostFehler.gesperrt }
        #endif
        guard let profil = Postprofil.ausPaket(quelle), let rueckweg = URL(string: profil.rueckkehr),
              let scheme = rueckweg.scheme, dialog == nil,
              let anker = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })?.windows.first(where: { $0.isKeyWindow })
        else { throw PostFehler.gesperrt }
        fenster = anker
        let versuch = UUID()
        vorgang = versuch
        let zufall = UUID().uuidString
        let pruefung = kodiert(Data((0..<48).map { _ in UInt8.random(in: 0...255) }))
        let abgleich = kodiert(Data(SHA256.hash(data: Data(pruefung.utf8))))
        var link = URLComponents(url: profil.anmelden, resolvingAgainstBaseURL: false)
        link?.queryItems = [
            .init(name: "client_id", value: profil.anwendung), .init(name: "redirect_uri", value: profil.rueckkehr),
            .init(name: "response_type", value: "code"), .init(name: "scope", value: profil.lesen),
            .init(name: "state", value: zufall), .init(name: "code_challenge", value: abgleich),
            .init(name: "code_challenge_method", value: "S256"), .init(name: "prompt", value: "select_account")
        ]
        guard let start = link?.url else { throw PostFehler.gesperrt }
        defer { if vorgang == versuch { dialog = nil } }
        let antwort: URL = try await withCheckedThrowingContinuation { weiter in
            let sitzung = ASWebAuthenticationSession(url: start, callbackURLScheme: scheme) { url, fehler in
                guard let url, fehler == nil else { weiter.resume(throwing: PostFehler.gesperrt); return }
                weiter.resume(returning: url)
            }
            sitzung.presentationContextProvider = self
            sitzung.prefersEphemeralWebBrowserSession = true
            dialog = sitzung
            if !sitzung.start() { weiter.resume(throwing: PostFehler.gesperrt) }
        }
        guard vorgang == versuch, let teile = URLComponents(url: antwort, resolvingAgainstBaseURL: false),
              teile.scheme == scheme, teile.host == rueckweg.host, teile.path == rueckweg.path,
              teile.user == nil, teile.password == nil, teile.port == rueckweg.port, teile.fragment == nil,
              let werte = teile.queryItems, !werte.contains(where: { $0.name == "error" }),
              werte.filter({ $0.name == "state" }).map(\.value) == [zufall],
              werte.filter({ $0.name == "code" }).count == 1,
              let code = werte.first(where: { $0.name == "code" })?.value, !code.isEmpty
        else { throw PostFehler.gesperrt }
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: profil.anwendung), .init(name: "code", value: code),
                           .init(name: "redirect_uri", value: profil.rueckkehr), .init(name: "code_verifier", value: pruefung),
                           .init(name: "grant_type", value: "authorization_code")]
        var anfrage = URLRequest(url: profil.tauschen)
        anfrage.httpMethod = "POST"
        anfrage.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        anfrage.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        let netz = PostTransport()
        let daten = try await netz.abruf(anfrage, grenze: 64_000)
        guard vorgang == versuch, let freigabe = try JSONSerialization.jsonObject(with: daten) as? [String: Any],
              let zugang = freigabe["access_token"] as? String, !zugang.isEmpty,
              (freigabe["token_type"] as? String)?.lowercased() == "bearer",
              let dauer = freigabe["expires_in"] as? Int, dauer > 0 else { throw PostFehler.abgelaufen }
        if let scope = freigabe["scope"] as? String {
            let rechte = Set(scope.split(separator: " ").map(String.init))
            guard rechte.contains(profil.lesen), rechte.isSubset(of: [profil.lesen, "openid", "email", "profile"]) else {
                throw PostFehler.gesperrt
            }
        }
        let ende = Date().addingTimeInterval(Double(dauer))
        return PostLeser(quelle: quelle) { abruf in
            guard Date() < ende else { throw PostFehler.abgelaufen }
            let (pfad, parameter) = try abruf.teile(quelle)
            var ziel = URLComponents(url: profil.basis.appendingPathComponent(pfad), resolvingAgainstBaseURL: false)
            ziel?.queryItems = parameter
            guard let url = ziel?.url, url.host == profil.basis.host else { throw PostFehler.gesperrt }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue("Bearer " + zugang, forHTTPHeaderField: "Authorization")
            if quelle == .outlook { req.setValue("outlook.body-content-type=\"text\"", forHTTPHeaderField: "Prefer") }
            return try await netz.abruf(req, grenze: 4_000_000)
        }
    }
}