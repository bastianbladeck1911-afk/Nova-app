import XCTest
import WebKit
import UIKit
import StoreKitTest
@testable import Spiel

final class SpielTests: XCTestCase {
    @MainActor
    func testSpielStartUndKarte() async throws {
        let bruecke = Bruecke()
        let bild = bruecke.ansichtBauen()
        bild.frame = UIScreen.main.bounds
        bild.layoutIfNeeded()
        defer {
            bild.configuration.userContentController.removeAllScriptMessageHandlers()
            bild.stopLoading()
        }

        // Der echte App-Browser muss die mitgelieferte Seite aus dem Paket laden.
        for _ in 0..<120 {
            if !bild.isLoading, bild.url?.isFileURL == true,
               (try? await bild.evaluateJavaScript("typeof window.appZustand === 'function'") as? Bool) == true {
                break
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTAssertEqual(bild.url?.lastPathComponent, "index.html")
        let sichtbar = try await bild.evaluateJavaScript("""
        (() => {
          const feld = document.getElementById('bild');
          if (!feld || feld.width <= 0 || feld.height <= 0) return false;
          const tafel = document.getElementById('tafel');
          document.querySelector('[data-r="karte"]').click();
          if (!tafel.classList.contains('offen') || !tafel.textContent.trim()) return false;
          document.querySelector('[data-r="dorf"]').click();
          return !tafel.classList.contains('offen') && typeof window.ladenAntwort === 'function';
        })()
        """)
        XCTAssertEqual(sichtbar as? Bool, true)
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
