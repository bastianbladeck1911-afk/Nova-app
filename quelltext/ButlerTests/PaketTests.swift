// Tests am fertigen App-Paket (Auftrag 023). Laufen nur in der Bauumgebung (Simulator), nicht am Mini-PC.
// Wichtigster Test: Jeder Erlaubnis-Text steht wirklich im App-Paket. Fehlt einer, beendet das iPhone die App
// in dem Moment, in dem sie um diese Erlaubnis bittet.
#if canImport(UIKit)
import XCTest
@testable import Butler

final class PaketTests: XCTestCase {
    func testErlaubnisTexteStehenImAppPaket() {
        let paket = Bundle(for: Erlaubnisse.self)
        for art in ErlaubnisArt.allCases {
            let text = paket.object(forInfoDictionaryKey: art.infoSchluessel) as? String ?? ""
            XCTAssertTrue(text.count > 20, "Erlaubnis-Text fehlt im App-Paket: \(art.infoSchluessel)")
        }
    }

    @MainActor
    func testStartLiestNurDenStand() {
        let erlaubnisse = Erlaubnisse()
        XCTAssertEqual(erlaubnisse.alle.count, ErlaubnisArt.allCases.count)
    }
}
#endif
