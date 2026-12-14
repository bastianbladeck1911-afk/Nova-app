import SwiftUI
import WebKit

@main
struct MeisterbudeApp: App {
    var body: some Scene {
        WindowGroup {
            Spielfeld()
                .ignoresSafeArea()
                .background(Color(red: 13 / 255, green: 16 / 255, blue: 32 / 255))
                .preferredColorScheme(.dark)
        }
    }
}

/// Zeigt das fest eingebaute Spiel. Kein Netz: Es wird nur die Datei aus dem App-Paket geladen.
struct Spielfeld: UIViewRepresentable {
    func makeCoordinator() -> Bruecke { Bruecke() }

    func makeUIView(context: Context) -> WKWebView {
        let einstellung = WKWebViewConfiguration()
        einstellung.userContentController.add(context.coordinator, name: "speichern")
        einstellung.userContentController.add(context.coordinator, name: "ruckeln")
        let ansicht = WKWebView(frame: .zero, configuration: einstellung)
        ansicht.isOpaque = false
        ansicht.backgroundColor = .clear
        ansicht.scrollView.contentInsetAdjustmentBehavior = .never
        ansicht.scrollView.bounces = false
        ansicht.navigationDelegate = context.coordinator
        context.coordinator.laden(ansicht)
        return ansicht
    }

    func updateUIView(_ ansicht: WKWebView, context: Context) {}
}

/// Verbindet das Spiel mit dem iPhone: Spielstand sichern und vibrieren.
final class Bruecke: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let schluessel = "spielstand"
    private let leicht = UIImpactFeedbackGenerator(style: .light)
    private let stark = UIImpactFeedbackGenerator(style: .heavy)
    private let erfolg = UINotificationFeedbackGenerator()

    func laden(_ ansicht: WKWebView) {
        let inhalt = ansicht.configuration.userContentController
        inhalt.removeAllUserScripts()
        if let stand = UserDefaults.standard.string(forKey: schluessel),
           let daten = try? JSONSerialization.data(withJSONObject: [stand]),
           let liste = String(data: daten, encoding: .utf8) {
            inhalt.addUserScript(WKUserScript(source: "window.GESPEICHERT = \(liste)[0];",
                                              injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        if let datei = Bundle.main.url(forResource: "index", withExtension: "html") {
            ansicht.loadFileURL(datei, allowingReadAccessTo: datei)
        }
    }

    func userContentController(_ steuerung: WKUserContentController, didReceive nachricht: WKScriptMessage) {
        guard let text = nachricht.body as? String else { return }
        if nachricht.name == "speichern" {
            UserDefaults.standard.set(text, forKey: schluessel)
        } else if text == "leicht" {
            leicht.impactOccurred()
        } else if text == "stark" {
            stark.impactOccurred()
        } else if text == "erfolg" {
            erfolg.notificationOccurred(.success)
        }
    }

    func webViewWebContentProcessDidTerminate(_ ansicht: WKWebView) {
        laden(ansicht)
    }
}
