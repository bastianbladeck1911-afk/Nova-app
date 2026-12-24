import Combine
import UIKit
import WebKit

/// Verbindet das Spiel (index.html) mit dem iPhone.
/// Spiel -> App (window.webkit.messageHandlers):
///   speichern {k, v}  Spielstand-Platz in die Datei im App-Ordner (v = null: löschen)
///   ruckeln   "leicht" | "mittel" | "stark" | "erfolg"   Haptik
///   laden     {art: "stand" | "kaufen" | "wiederherstellen", was?}   Käufe über StoreKit
/// App -> Spiel: window.ladenAntwort({gekauft, preise, meldung}), window.appZustand("hintergrund" | "vordergrund"),
///   beim Seitenstart window.APP_SPEICHER = {Platz: Text}.
@MainActor
final class Bruecke: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    // Startwerte ohne eigenen init: Bruecke() bleibt so ohne Actor-Bindung erzeugbar (für @StateObject)
    private var speicher = Spielstand()
    private var seite = ""
    private var isoliert = false

    #if DEBUG
    func testSpeicher(_ datei: Spielstand) {
        precondition(ansicht == nil)
        speicher = datei
        isoliert = true
    }
    #endif
    private let laden = Laden()
    private weak var ansicht: WKWebView?
    private lazy var leicht = UIImpactFeedbackGenerator(style: .light)
    private lazy var mittel = UIImpactFeedbackGenerator(style: .medium)
    private lazy var stark = UIImpactFeedbackGenerator(style: .heavy)
    private lazy var erfolg = UINotificationFeedbackGenerator()
    private static let nachtblau = UIColor(red: 10 / 255, green: 16 / 255, blue: 38 / 255, alpha: 1)

    func ansichtBauen() -> WKWebView {
        let einstellung = WKWebViewConfiguration()
        if isoliert { einstellung.websiteDataStore = .nonPersistent() }
        let inhalt = einstellung.userContentController
        for name in ["speichern", "ruckeln", "laden", "neuLaden"] {
            inhalt.add(self, name: name)
        }
        einstellung.dataDetectorTypes = []
        let ansicht = WKWebView(frame: .zero, configuration: einstellung)
        ansicht.isOpaque = false
        ansicht.backgroundColor = Self.nachtblau
        ansicht.underPageBackgroundColor = Self.nachtblau
        ansicht.scrollView.backgroundColor = Self.nachtblau
        ansicht.scrollView.contentInsetAdjustmentBehavior = .never
        ansicht.scrollView.bounces = false
        ansicht.allowsBackForwardNavigationGestures = false
        ansicht.allowsLinkPreview = false
        ansicht.navigationDelegate = self
        ansicht.uiDelegate = self
        #if DEBUG
        ansicht.isInspectable = true // nur Testbau: Safari-Webinformationen am Mac
        #endif
        self.ansicht = ansicht
        laden.melden = { [weak self] daten in
            self?.anSpiel("ladenAntwort", daten)
        }
        if !isoliert { laden.starten() }
        seiteLaden(ansicht)
        return ansicht
    }

    /// Lädt die Seite aus dem App-Paket; vorher wird der Spielstand aus der Datei bereitgelegt.
    private func seiteLaden(_ ansicht: WKWebView, wiederanlauf: Bool = false) {
        let inhalt = ansicht.configuration.userContentController
        inhalt.removeAllUserScripts()
        let stand = speicher.snapshot()
        seite = UUID().uuidString
        let quelle = "window.wiederanlauf = \(wiederanlauf); window.speicherSeite = '\(seite)'; window.APP_SPEICHER = \(stand ?? "{}"); window.dateiFehlt = \(stand == nil);"
        inhalt.addUserScript(WKUserScript(source: quelle,
                                          injectionTime: .atDocumentStart, forMainFrameOnly: true))
        guard let datei = Self.spielDatei() else { return }
        ansicht.loadFileURL(datei, allowingReadAccessTo: datei)
    }

    private static func spielDatei() -> URL? {
        Bundle.main.url(forResource: "index", withExtension: "html")
    }

    func zustandMelden(hintergrund: Bool) {
        let text = hintergrund ? "hintergrund" : "vordergrund"
        ansicht?.evaluateJavaScript("window.appZustand && window.appZustand('\(text)'); void 0;", completionHandler: nil)
    }

    private func anSpiel(_ funktion: String, _ daten: [String: Any]) {
        guard let ansicht = ansicht,
              JSONSerialization.isValidJSONObject(daten),
              let json = try? JSONSerialization.data(withJSONObject: daten),
              let text = String(data: json, encoding: .utf8) else { return }
        ansicht.evaluateJavaScript("window.\(funktion) && window.\(funktion)(\(text)); void 0;", completionHandler: nil)
    }

    private func ruckeln(_ art: String) {
        switch art {
        case "leicht": leicht.impactOccurred()
        case "mittel": mittel.impactOccurred()
        case "stark": stark.impactOccurred()
        case "erfolg": erfolg.notificationOccurred(.success)
        default: break
        }
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ steuerung: WKUserContentController, didReceive nachricht: WKScriptMessage) {
        switch nachricht.name {
        case "speichern":
            guard nachricht.frameInfo.isMainFrame, nachricht.webView === ansicht,
                  let daten = nachricht.body as? [String: Any],
                  daten["seite"] as? String == seite,
                  let nummer = daten["nr"] as? Int, nummer > 0,
                  let k = daten["k"] as? String,
                  daten["v"] is String || daten["v"] is NSNull else { return }
            let ok = speicher.setzen(k, daten["v"] as? String)
            anSpiel("speicherAntwort", ["seite": seite, "nr": nummer, "ok": ok])
        case "neuLaden":
            if let ansicht { seiteLaden(ansicht) }
        case "ruckeln":
            if let art = nachricht.body as? String { ruckeln(art) }
        case "laden":
            guard !isoliert else { return }
            guard let daten = nachricht.body as? [String: Any], let art = daten["art"] as? String else { return }
            let was = daten["was"] as? String
            Task { await self.laden.ausfuehren(art: art, was: was) }
        default:
            break
        }
    }

    // MARK: WKNavigationDelegate: nur die eingebaute Seite, alles andere wird blockiert (kein Netz)

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        if url.isFileURL, let erlaubt = Self.spielDatei(),
           url.standardizedFileURL.path == erlaubt.standardizedFileURL.path {
            return .allow
        }
        if url.absoluteString == "about:blank" { return .allow }
        return .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // WebKit-Prozess vom System beendet (z. B. Speicherdruck): Seite mit dem Stand aus der Datei neu laden
        seiteLaden(webView, wiederanlauf: true)
    }

    // MARK: WKUIDelegate: keine neuen Fenster (window.open, target=_blank)

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        nil
    }
}
