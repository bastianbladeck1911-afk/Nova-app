import XCTest
@testable import Butler

final class EingangsAufrufTests: XCTestCase {
    func testEingangsAufrufAkzeptiertNurEinFestesZiel() {
        XCTAssertTrue(EingangsAnfrage.passend(URL(string: "novakompass://eingang")!))
        for url in ["novakompass://eingang?befehl=app", "novakompass://eingang#text",
                    "novakompass://eingang/passwort", "https://eingang", "novakompass://anderes"] {
            XCTAssertFalse(EingangsAnfrage.passend(URL(string: url)!))
        }
    }

    func testEingangsAufrufVerfaelltNachNeunzigSekunden() {
        let zeit = Date(timeIntervalSince1970: 1000)
        let wunsch = EingangsAnfrage(erzeugt: zeit)
        XCTAssertFalse(wunsch.gueltig(am: zeit.addingTimeInterval(-1)))
        XCTAssertTrue(wunsch.gueltig(am: zeit.addingTimeInterval(30)))
        XCTAssertFalse(wunsch.gueltig(am: zeit.addingTimeInterval(91)))
    }
}
