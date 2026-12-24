#if DEBUG && targetEnvironment(simulator)
import XCTest
import SwiftUI
import UIKit
import WebKit
@testable import Spiel

final class ExpeditionTests: XCTestCase {
    // Zweite Runde, 17 Fracht, ein entfernter Haufen. Keine Expeditionsdaten.
    private let probe = Data(#"{"lichterdorf.staub.v1.0":"{\"d\":\"{\\\"v\\\":1,\\\"seq\\\":42,\\\"n\\\":4,\\\"coins\\\":2100,\\\"lv\\\":[4,4,4,4,4,4,4,4,4,4,4,4],\\\"hp\\\":[1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],\\\"cargo\\\":17,\\\"done\\\":false,\\\"round\\\":1}\",\"p\":\"ae44458c:377\"}"}"#.utf8)
    private let bereit = """
    document.readyState==='complete' && !document.hidden &&
    document.querySelector('#karte')?.textContent==='Orbit' &&
    document.querySelector('#aktion')?.textContent==='Weiter' &&
    !document.querySelector('#aktion').disabled
    """

    @MainActor
    private func warten(_ web: WKWebView, _ bedingung: String, sekunden: Int = 30,
                        zeile: UInt = #line) async throws {
        for _ in 0..<(sekunden * 5) {
            if let wert = try? await web.evaluateJavaScript(bedingung), wert as? Bool == true { return }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        throw NSError(domain: "Expedition.Zeit", code: Int(zeile))
    }

    @MainActor
    private func pruefen(_ web: WKWebView, _ code: String, zeile: UInt = #line) async throws {
        let ok = try await web.evaluateJavaScript(code)
        guard ok as? Bool == true else { throw NSError(domain: "Expedition.Pruefung", code: Int(zeile)) }
    }

    @MainActor
    private func mitSpiel(_ ort: URL, _ test: @MainActor (WKWebView, Bruecke) async throws -> Void) async throws {
        let bruecke = Bruecke()
        bruecke.testSpeicher(Spielstand(datei: ort))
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
            if let web = finden(host.view), !web.bounds.isEmpty {
                try await warten(web, bereit)
                XCTAssertEqual(web.bounds.size, CGSize(width: 320, height: 568))
                XCTAssertFalse(web.configuration.websiteDataStore.isPersistent)
                try await test(web, bruecke)
                return
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("Spielfeld fehlt")
    }

    private func vorbereiten() throws -> URL {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: false)
        let ort = ordner.appendingPathComponent("probe.json")
        try probe.write(to: ort, options: .withoutOverwriting)
        return ort
    }

    private let start = """
    (() => {
      const el=id=>document.getElementById(id);
      el('karte').click();
      if(el('orbit').hidden || !el('bauen').disabled)return false;
      const ziel=el('orbit').querySelectorAll('.trip')[1];
      ziel.scrollIntoView({block:'center'});
      ziel.click();
      return el('ort').textContent==='Rettung' && el('aktion').textContent==='Pause'
          && el('staub').classList.contains('flug');
    })()
    """

    @MainActor
    func testExpeditionStartUndAbbruch() async throws {
        let ort = try vorbereiten()
        defer { try? FileManager.default.removeItem(at: ort.deletingLastPathComponent()) }
        try await mitSpiel(ort) { web, bruecke in
            try await self.pruefen(web, self.start)
            try await self.warten(web, "!document.getElementById('ziel').hidden")
            bruecke.zustandMelden(hintergrund: true)
            try await self.warten(web, "document.getElementById('werk').textContent==='Abbrechen'")
            bruecke.zustandMelden(hintergrund: false)
            try await self.pruefen(web, """
            (() => {
              const el=id=>document.getElementById(id);
              if(el('aktion').textContent!=='Weiter')return false;
              el('werk').click();
              if(el('orbit').hidden || !el('bauen').disabled)return false;
              el('zu').click();
              return el('ort').textContent==='Honigkrater' && el('menge').textContent==='Tank 17 / 56'
                && !el('staub').classList.contains('flug');
            })()
            """)
        }
        XCTAssertTrue(try Data(contentsOf: ort) == probe)
    }

    // Ausschließlich Pointerereignisse. Spieluhr, Wegpunkte, Bewegung und Prämie bleiben beim Spiel.
    private let steuern = """
    (() => {
      const el=id=>document.getElementById(id), feld=el('feld');
      const finger=(type,x,y)=>feld.dispatchEvent(new PointerEvent(type,{
        pointerId:9,isPrimary:true,pointerType:'touch',clientX:x,clientY:y,bubbles:true
      }));
      finger('pointerdown',160,290);
      window.etappen=new Set();
      function lenken(){
        if(!el('staub').classList.contains('flug')){
          finger('pointerup',160,290);
          return;
        }
        window.etappen.add(el('sauber').textContent);
        const p=el('ziel');
        if(!p.hidden){
          const m=new DOMMatrix(getComputedStyle(p).transform);
          const r=43/Math.max(.001,Math.hypot(m.a,m.b));
          finger('pointermove',160-r*m.b,290+r*m.a);
        }
        requestAnimationFrame(lenken);
      }
      requestAnimationFrame(lenken);
      return true;
    })()
    """

    private func stand(_ ort: URL, platz: Int) throws -> [String:Any] {
        let datei = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: ort))
        let text = try XCTUnwrap(datei["lichterdorf.staub.v1.\(platz)"])
        let paket = try JSONDecoder().decode([String:String].self, from: Data(text.utf8))
        let inhalt = try XCTUnwrap(paket["d"])
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(inhalt.utf8)) as? [String:Any])
    }

    @MainActor
    func testExpeditionPraemieBauUndNeustart() async throws {
        let ort = try vorbereiten()
        defer { try? FileManager.default.removeItem(at: ort.deletingLastPathComponent()) }
        let alt = try stand(ort, platz: 0)
        try await mitSpiel(ort) { web, _ in
            try await self.pruefen(web, self.start)
            try await self.pruefen(web, self.steuern)
            try await self.warten(web, """
            !document.querySelector('#orbit').hidden && window.etappen.size===8 &&
            document.querySelector('.orbitNote')?.textContent.includes('+1200 Licht') &&
            document.querySelector('#speicherWarnung').dataset.stand==='bestaetigt'
            """, sekunden: 180)
            let nachFlug = try self.stand(ort, platz: 1)
            XCTAssertEqual(nachFlug["coins"] as? Int, 3300)
            XCTAssertEqual(nachFlug["seq"] as? Int, 43)
            try await self.pruefen(web, """
            (()=>{const b=document.getElementById('bauen');if(b.disabled)return false;
              b.click();return document.getElementById('anzug')!==null})()
            """)
            try await self.warten(web, "document.querySelector('#speicherWarnung').dataset.stand==='bestaetigt'")
        }
        let neu = try stand(ort, platz: 0)
        XCTAssertEqual(neu["coins"] as? Int, 700)
        XCTAssertEqual(neu["seq"] as? Int, 44)
        for k in ["n","round","cargo","lv","hp","done","v"] {
            XCTAssertTrue((alt[k] as? NSObject)?.isEqual(neu[k]) == true)
        }
        let orbit = try XCTUnwrap(neu["orbit"] as? [String:Any])
        XCTAssertEqual(orbit["base"] as? [Int], [1,0,0,0,0,0])
        XCTAssertEqual(orbit["suit"] as? Int, 0)
        let best = try XCTUnwrap(orbit["best"] as? [Int])
        XCTAssertEqual(best.count, 72)
        XCTAssertEqual(best.indices.filter { best[$0] > 0 }, [1])
        let gesichert = try Data(contentsOf: ort)
        // Frische SwiftUI-Hülle mit eigener nicht persistenter WKWebView. Nur die Datei bleibt.
        try await mitSpiel(ort) { web, _ in
            try await self.pruefen(web, """
            (() => {
              const el=id=>document.getElementById(id);
              el('karte').click();
              return el('titel').textContent==='Orbit · ✦ 700' &&
                el('anzug')?.textContent==='Standardanzug wählen' &&
                el('orbit').querySelectorAll('.trip')[1].textContent.includes('Bestzeit') &&
                el('menge').textContent==='Tank 17 / 56';
            })()
            """)
        }
        XCTAssertTrue(try Data(contentsOf: ort) == gesichert)
    }

    @MainActor
    func testExpeditionKleinesFenster() async throws {
        let ort = try vorbereiten()
        defer { try? FileManager.default.removeItem(at: ort.deletingLastPathComponent()) }
        try await mitSpiel(ort) { web, _ in
            try await self.pruefen(web, """
            (() => {
              const el=id=>document.getElementById(id);
              el('karte').click();
              const feld=el('orbit'),routen=feld.querySelectorAll('.trip');
              const erreichbar=b=>{
                const r=b.getBoundingClientRect();
                return r.left>=0 && r.right<=innerWidth && r.top>=0 && r.bottom<=innerHeight &&
                  b.contains(document.elementFromPoint(r.left+r.width/2,r.top+r.height/2));
              };
              if(innerWidth!==320 || innerHeight!==568 || feld.scrollWidth>feld.clientWidth ||
                !erreichbar(el('plan')) || !erreichbar(el('zu')) || routen.length!==3)return false;
              for(const b of routen){
                b.scrollIntoView({block:'nearest'});
                if(!erreichbar(b))return false;
              }
              return feld.scrollTop>0 && erreichbar(el('zu'));
            })()
            """)
        }
    }
}
#endif
