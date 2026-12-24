#if DEBUG && targetEnvironment(simulator)
import XCTest
import SwiftUI
import UIKit
import WebKit
@testable import Spiel

final class LandungTests: XCTestCase {
    @MainActor
    private func warten(_ web: WKWebView, _ bedingung: String, zeile: UInt = #line) async throws {
        for _ in 0..<150 {
            if let wert = try? await web.evaluateJavaScript(bedingung), wert as? Bool == true { return }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        throw NSError(domain: "Landung.Zeit", code: Int(zeile))
    }

    @MainActor
    func testLandungUndSpielstartAufKleinemBildschirm() async throws {
        let fm = FileManager.default
        let ordner = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: ordner, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: ordner) }
        let datei = ordner.appendingPathComponent("start.json")
        let bruecke = Bruecke()
        bruecke.testSpeicher(Spielstand(datei: datei))
        let host = UIHostingController(rootView: Hauptansicht(bruecke: bruecke))
        host.safeAreaRegions = []
        let fenster = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow })
        let wurzel = try XCTUnwrap(fenster.rootViewController)
        wurzel.addChild(host)
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 568)
        wurzel.view.addSubview(host.view)
        host.didMove(toParent: wurzel)
        func finden(_ v: UIView) -> WKWebView? {
            if let web = v as? WKWebView { return web }
            for k in v.subviews { if let web = finden(k) { return web } }
            return nil
        }
        defer {
            finden(host.view)?.configuration.userContentController.removeAllScriptMessageHandlers()
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        for _ in 0..<100 {
            host.view.layoutIfNeeded()
            if finden(host.view)?.bounds.size == CGSize(width: 320, height: 568) { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let web = try XCTUnwrap(finden(host.view))
        XCTAssertEqual(web.bounds.size, CGSize(width: 320, height: 568))
        XCTAssertFalse(web.configuration.websiteDataStore.isPersistent)
        try await warten(web, """
        (() => {
          if (document.readyState!=='complete' || document.hidden) return false;
          const el=s=>document.querySelector(s), feld=el('#feld'), knopf=el('#aktion');
          if (!feld || !knopf || knopf.disabled || knopf.textContent!=='Spielen') return false;
          const gl=feld.getContext('webgl2');
          if (!gl || gl.isContextLost() || !gl.drawingBufferWidth || !gl.drawingBufferHeight) return false;
          const programm=gl.getParameter(gl.CURRENT_PROGRAM);
          if (!programm || !(gl.getUniform(programm,gl.getUniformLocation(programm,'eye'))[3]>0)) return false;
          const sichtbar=e=>{
            const r=e.getBoundingClientRect(), stil=getComputedStyle(e);
            return r.width>0 && r.height>0 && r.left>=0 && r.right<=innerWidth+1 &&
              r.top>=0 && r.bottom<=innerHeight+1 && stil.visibility==='visible' && +stil.opacity>0;
          };
          const titel=el('#start h1'), text=el('#auftrag'), b=knopf.getBoundingClientRect();
          return el('#staub').classList.contains('landung') && titel.textContent==='Lichtreflex' &&
            [titel,el('#start h1 span'),el('#start small'),text,knopf].every(sichtbar) &&
            titel.getBoundingClientRect().bottom<=el('#start small').getBoundingClientRect().top+1 &&
            text.getBoundingClientRect().bottom<=b.top && b.height>=43 &&
            ['.kopfzeile','.fort','.werte'].every(s=>!el('#staub > '+s).getClientRects().length) &&
            document.elementFromPoint(b.x+b.width/2,b.y+b.height/2)===knopf;
        })()
        """)
        XCTAssertEqual(web.url?.lastPathComponent, "index.html")
        _ = try await web.evaluateJavaScript("document.getElementById('aktion').click()")
        try await warten(web, """
        (() => {
          const el=s=>document.querySelector(s);
          return el('#aktion').textContent==='Pause' && !el('#staub').classList.contains('landung') &&
            !el('#start').getClientRects().length && el('#sauber').textContent.includes('75 übrig') &&
            ['.kopfzeile','.fort','.werte','#stick','#tank'].every(s=>el('#staub > '+s).getClientRects().length>0) &&
            el('#speicherWarnung').dataset.stand==='bestaetigt';
        })()
        """)
        XCTAssertTrue(fm.fileExists(atPath: datei.path))
    }
}
#endif
