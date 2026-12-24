#if DEBUG && targetEnvironment(simulator)
import XCTest
import WebKit
import UIKit
@testable import Spiel

final class MondTests: XCTestCase {
    // Synthetische Runde der 2D-Fassung einschließlich beider Mondplätze und Dorf.
    private let probe = Data(#"""
    {"lichterdorf.staub.v1.1": "{\"d\":\"{\\\"v\\\":1,\\\"seq\\\":3,\\\"n\\\":0,\\\"coins\\\":10,\\\"lv\\\":[0,0,0,0,0,0,0,0,0,0,0,0],\\\"hp\\\":[0,0,1,0,1,0,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],\\\"cargo\\\":5,\\\"done\\\":false,\\\"round\\\":0}\",\"p\":\"8daed5ad:253\"}", "lichterdorf.staub.v1.0": "{\"d\":\"{\\\"v\\\":1,\\\"seq\\\":4,\\\"n\\\":0,\\\"coins\\\":10,\\\"lv\\\":[0,0,0,0,0,0,0,0,0,0,0,0],\\\"hp\\\":[0,0,1,0,1,0,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],\\\"cargo\\\":5,\\\"done\\\":false,\\\"round\\\":0}\",\"p\":\"ae4e6a06:253\"}", "lichterdorf.platz.A": "{\"z\":1,\"p\":\"77f7840c:666\",\"d\":\"{\\\"v\\\":1,\\\"dorf\\\":1,\\\"funken\\\":10,\\\"splitter\\\":0,\\\"haeuser\\\":[{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0},{\\\"L\\\":0}],\\\"kabel\\\":[],\\\"umspanner\\\":[],\\\"blasen\\\":[{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0},{\\\"n\\\":0,\\\"t\\\":0}],\\\"blasenSchnitt\\\":0,\\\"spielzeit\\\":0,\\\"zeit\\\":1798075127243,\\\"rev\\\":0,\\\"vollendet\\\":[],\\\"tutorial\\\":0,\\\"hinweise\\\":{},\\\"statistik\\\":{\\\"blasen\\\":0,\\\"kaeufe\\\":0,\\\"raetsel\\\":0},\\\"einstellungen\\\":{\\\"ton\\\":true,\\\"musik\\\":true,\\\"haptik\\\":true,\\\"farbenblind\\\":false,\\\"gross\\\":false,\\\"sprache\\\":\\\"de\\\"},\\\"zaehler\\\":1,\\\"sterne\\\":{},\\\"autoT\\\":0,\\\"vollversion\\\":false,\\\"kaeufe\\\":{},\\\"himmel\\\":0,\\\"erfolge\\\":{},\\\"tage\\\":{}}\"}"}
    """#.utf8)

    @MainActor
    private func warten(_ web: WKWebView, _ ausdruck: String) async throws {
        for _ in 0..<120 {
            if let wert = try? await web.evaluateJavaScript(ausdruck), wert as? Bool == true { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw NSError(domain: "Mondprobe", code: 1)
    }

    @MainActor
    func testMigrationKameraUndWiederanlauf() async throws {
        let fm = FileManager.default
        let ordner = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: ordner, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: ordner) }
        let alt = ordner.appendingPathComponent("alt")
        let neu = ordner.appendingPathComponent("neu")
        try probe.write(to: alt, options: .withoutOverwriting)
        let bruecke = Bruecke()
        bruecke.testSpeicher(Spielstand(datei: neu, alt: alt))
        let web = bruecke.ansichtBauen()
        let fenster = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow })
        web.frame = fenster.bounds
        fenster.addSubview(web)
        defer {
            web.configuration.userContentController.removeAllScriptMessageHandlers()
            web.removeFromSuperview()
        }
        let bereit = """
        document.readyState==='complete' && document.querySelector('#aktion')?.textContent==='Weiter'
        && !document.querySelector('#aktion').disabled
        """
        try await warten(web, bereit)
        XCTAssertFalse(fm.fileExists(atPath: neu.path))
        let start = try await web.evaluateJavaScript("""
        (()=>{
          const el=id=>document.getElementById(id), f=el('feld'), g=f.getContext('webgl2');
          const p=g.getParameter(g.CURRENT_PROGRAM), u=g.getUniformLocation(p,'eye');
          window.kamera=()=>Array.from(g.getUniform(p,u));
          window.geste=(typ,x)=>f.dispatchEvent(new PointerEvent(typ,{
            pointerId:7,isPrimary:true,pointerType:'touch',clientX:x,clientY:310,bubbles:true
          }));
          if(!el('punkte').textContent.includes('10'))return false;
          el('aktion').click();
          window.vorher=kamera();geste('pointerdown',160);geste('pointermove',215);
          return el('aktion').textContent==='Pause';
        })()
        """)
        XCTAssertEqual(start as? Bool, true)
        try await warten(web, "Math.abs(kamera()[0]-vorher[0])>0.04")
        _ = try await web.evaluateJavaScript("geste('pointerup',215);void 0")
        bruecke.zustandMelden(hintergrund: true)
        try await warten(web, bereit + " && document.querySelector('#speicherWarnung').dataset.stand==='bestaetigt'")
        bruecke.zustandMelden(hintergrund: false)
        let daten = try Data(contentsOf: neu)
        let stand = try JSONDecoder().decode([String:String].self, from: daten)
        let original = try JSONDecoder().decode([String:String].self, from: probe)
        XCTAssertNotEqual(stand, original)
        XCTAssertEqual(stand["lichterdorf.platz.A"], original["lichterdorf.platz.A"])
        let seite = try await web.evaluateJavaScript("window.speicherSeite")
        let id = try XCTUnwrap(seite as? String)
        // Delegat simuliert. Kein Abschießen des WebKit-Prozesses.
        bruecke.webViewWebContentProcessDidTerminate(web)
        try await warten(web, bereit + " && window.speicherSeite !== '\(id)'")
        let erhalten = try await web.evaluateJavaScript("window.APP_SPEICHER")
        XCTAssertTrue((erhalten as? [String:String]) == stand)
        XCTAssertTrue(try Data(contentsOf: alt) == probe)
    }
}
#endif
