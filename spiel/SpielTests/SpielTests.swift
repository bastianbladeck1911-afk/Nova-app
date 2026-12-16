import XCTest
import WebKit
import UIKit
import StoreKitTest
@testable import Spiel

final class SpielTests: XCTestCase {
    @MainActor
    func testSpielStartUndKarte() async throws {
        // Prüfen, was die gestartete App tatsächlich zeigt. Kein zweiter Browser,
        // der ohne Fenster noch eine Zeichenfläche der Größe null haben kann.
        func spielfeld(in view: UIView) -> WKWebView? {
            guard !view.isHidden, view.alpha > 0 else { return nil }
            if let web = view as? WKWebView, !web.bounds.isEmpty { return web }
            for child in view.subviews {
                if let web = spielfeld(in: child) { return web }
            }
            return nil
        }

        var gefunden: WKWebView?
        for _ in 0..<180 {
            let fenster = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }.filter { !$0.isHidden }
            if let web = fenster.compactMap({ spielfeld(in: $0) }).first,
               !web.isLoading, web.url?.isFileURL == true {
                let bereit = try? await web.evaluateJavaScript("""
                (() => {
                  const feld = document.getElementById('bild');
                  return document.readyState === 'complete' && !document.hidden &&
                    feld && feld.width > 0 && feld.height > 0 &&
                    typeof window.appZustand === 'function' && typeof window.ladenAntwort === 'function';
                })()
                """)
                if bereit as? Bool == true { gefunden = web; break }
            }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        let bild = try XCTUnwrap(gefunden, "Spiel im App-Fenster nicht bereit")
        XCTAssertEqual(bild.url?.lastPathComponent, "index.html")
        let offen = try await bild.evaluateJavaScript("""
        (() => {
          document.querySelector('#reiter [data-r="karte"]').click();
          const tafel = document.getElementById('tafel');
          return tafel.classList.contains('offen') && tafel.textContent.trim().length > 0;
        })()
        """)
        XCTAssertEqual(offen as? Bool, true, "Karte fehlt")
        let zurueck = try await bild.evaluateJavaScript("""
        (() => {
          document.querySelector('#reiter [data-r="dorf"]').click();
          return !document.getElementById('tafel').classList.contains('offen');
        })()
        """)
        XCTAssertEqual(zurueck as? Bool, true, "Dorf nicht wieder sichtbar")
    }

    func testSpeicherUeberNeustart() throws {
        let platz = "lichterdorf.pruefung"
        let speicher = Spielstand()
        defer { speicher.setzen(platz, nil) }
        speicher.setzen(platz, "erste Runde")
        speicher.setzen("fremd", "nicht speichern")
        func lesen() throws -> [String: String] {
            try JSONDecoder().decode([String: String].self, from: Data(Spielstand().alsJSON().utf8))
        }
        XCTAssertEqual(try lesen()[platz], "erste Runde")
        XCTAssertNil(try lesen()["fremd"])
        speicher.setzen(platz, String(repeating: "x", count: 4_000_001))
        XCTAssertEqual(try lesen()[platz], "erste Runde")
        speicher.setzen(platz, nil)
        XCTAssertNil(try lesen()[platz])
    }

    @MainActor
    func testLokalerKaufUndWiederherstellung() async throws {
        // Ausschließlich Apples lokale Testumgebung im Simulator.
        #if targetEnvironment(simulator)
        let sitzung = try SKTestSession(configurationFileNamed: "Lichterdorf")
        sitzung.disableDialogs = true
        sitzung.clearTransactions()
        defer { sitzung.clearTransactions() }
        var gekauft: [String]?
        var meldung: String?
        let laden = Laden()
        laden.melden = { stand in
            gekauft = stand["gekauft"] as? [String]
            meldung = stand["meldung"] as? String
        }
        await laden.ausfuehren(art: "stand", was: nil)
        XCTAssertEqual(gekauft, [])
        await laden.ausfuehren(art: "kaufen", was: "voll")
        XCTAssertEqual(meldung, "gekauft")
        XCTAssertEqual(gekauft, ["voll"])
        let neu = Laden()
        gekauft = nil
        neu.melden = laden.melden
        await neu.ausfuehren(art: "wiederherstellen", was: nil)
        XCTAssertEqual(meldung, "wiederhergestellt")
        XCTAssertEqual(gekauft, ["voll"])
        #else
        XCTFail("Dieser Test braucht den Simulator")
        #endif
    }
}
