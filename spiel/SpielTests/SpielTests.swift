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
                  const feld = document.getElementById('feld');
                  return document.readyState === 'complete' && !document.hidden &&
                    feld && feld.clientWidth > 0 && feld.clientHeight > 0 &&
                    typeof window.appZustand === 'function' && !document.getElementById('aktion').disabled;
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
          const el = id => document.getElementById(id);
          el('karte').click();
          if (el('blattNeu').hidden || el('liste').querySelectorAll('button').length !== 6) return false;
          el('zu').click();
          el('werk').click();
          if (el('liste').querySelectorAll('button').length !== 12) return false;
          el('zu').click();
          el('dorf').click();
          if (el('klassik').hidden || typeof window.ladenAntwort !== 'function') return false;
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
        let ort = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let speicher = Spielstand(datei:ort)
        defer { try? FileManager.default.removeItem(at:ort) }
        speicher.setzen(platz, "erste Runde")
        speicher.setzen("fremd", "nicht speichern")
        func lesen() throws -> [String: String] {
            try JSONDecoder().decode([String: String].self, from: Data(Spielstand(datei:ort).alsJSON().utf8))
        }
        XCTAssertEqual(try lesen()[platz], "erste Runde")
        XCTAssertNil(try lesen()["fremd"])
        speicher.setzen(platz, String(repeating: "x", count: 4_000_001))
        XCTAssertEqual(try lesen()[platz], "erste Runde")
        speicher.setzen(platz, nil)
        XCTAssertNil(try lesen()[platz])
    }

    func testDorfUndStaubBleibenGetrennt() throws {
        let ort = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let alt = ["lichterdorf.platz.A":"vorher"]
        let original = try JSONEncoder().encode(alt)
        try original.write(to:ort)
        let a = Spielstand(datei:ort), b = Spielstand(datei:ort)
        XCTAssertTrue(a.setzen("lichterdorf.staub.v1.0","erste Runde"))
        XCTAssertTrue(b.setzen("lichterdorf.platz.B","weiter"))
        let neu = try JSONDecoder().decode([String:String].self,from:Data(contentsOf:ort))
        XCTAssertEqual(neu.count,3)
        XCTAssertEqual(neu["lichterdorf.platz.A"],"vorher")
        XCTAssertEqual(try Data(contentsOf:ort.appendingPathExtension("vor-staub")),original)
        let kaputt = Data("defekt".utf8)
        try kaputt.write(to:ort)
        XCTAssertNil(a.snapshot())
        XCTAssertFalse(b.setzen("lichterdorf.staub.v1.1","neu"))
        XCTAssertEqual(try Data(contentsOf:ort),kaputt)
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
