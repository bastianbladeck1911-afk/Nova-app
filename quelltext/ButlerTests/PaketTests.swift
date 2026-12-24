// Tests am fertigen App-Paket (Auftrag 023, 025). Laufen nur in der Bauumgebung (Simulator), nicht am Mini-PC.
// Wichtigster Test: Jeder Erlaubnis-Text steht wirklich im App-Paket. Fehlt einer, beendet das iPhone die App
// in dem Moment, in dem sie um diese Erlaubnis bittet.
#if canImport(UIKit)
import XCTest
import UIKit
@testable import Butler

final class PaketTests: XCTestCase {
    @MainActor
    func testKompassRessourcen() {
        for name in ["Fraunces-Regular", "Fraunces-Italic", "DMSans-Regular", "DMSans-Bold"] {
            XCTAssertEqual(UIFont(name: name, size: 17)?.fontName, name)
        }
        for name in ["Sky", "Mountains", "Forest", "Night", "Shore", "Stars", "Birds", "Boat", "Map"] {
            XCTAssertNotNil(UIImage(named: "Kompass" + name))
        }
    }

    func testErlaubnisTexteStehenImAppPaket() {
        let paket = Bundle(for: Erlaubnisse.self)
        for art in ErlaubnisArt.allCases {
            let text = paket.object(forInfoDictionaryKey: art.infoSchluessel) as? String ?? ""
            XCTAssertTrue(text.count > 20, "Erlaubnis-Text fehlt im App-Paket: \(art.infoSchluessel)")
        }
    }

    /// Ohne Koppeln kennt die App keine Gegenstelle: Sie sendet nichts und merkt sich nichts.
    @MainActor
    func testOhneKoppelnIstNichtsVerbunden() {
        Merker.entfernen()
        let nova = Nova()
        XCTAssertFalse(nova.gekoppelt)
        XCTAssertEqual(nova.stand, .nichtGekoppelt)
        XCTAssertFalse(nova.senden("Testsatz", gesprochen: false))
        XCTAssertNil(nova.unterwegs)
        XCTAssertNil(Merker.lesen())
    }

    @MainActor
    func testStartLiestNurDenStand() {
        let erlaubnisse = Erlaubnisse()
        XCTAssertEqual(erlaubnisse.alle.count, ErlaubnisArt.allCases.count)
    }

    func testNetzAngabeStehtImPaket() {
        let ats = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        // Bestandsschutz bis zur gesonderten ATS-Abnahme, keine Forderung nach einer Ausnahme.
        XCTAssertEqual(ats?.count,1)
        XCTAssertEqual(ats?["NSAllowsArbitraryLoads"] as? Bool, true)
        let zweck = Bundle.main.object(forInfoDictionaryKey:"NSLocalNetworkUsageDescription") as? String
        XCTAssertEqual(zweck,"Nova gleicht deine Aufgaben im Heim-WLAN direkt mit dem von dir gekoppelten Nova-Server ab.")
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey:"NSBonjourServices"))
    }
}
#endif
