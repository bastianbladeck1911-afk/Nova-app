import XCTest
@testable import Butler

final class KartenstatusTests: XCTestCase {
    private func probe(_ id: String, wert: String = "probe") -> Frage {
        Frage(kennung: id, text: "Testfrage", empfehlung: "", stufe: .einfach, pruefwert: wert, laeuft_ab_in: 30)
    }
    func testKarteNachAntwortAuchBeiSpaeterAlterListeGeschlossen() throws {
        var stand = Kartenstatus()
        let erst = probe("eins"), zweite = probe("zwei")
        stand.erledigen(erst)
        let data = try JSONEncoder().encode(stand)
        let neu = try JSONDecoder().decode(Kartenstatus.self, from: data)
        XCTAssertEqual(neu.filtern([erst, zweite, erst]).offen, [zweite])
        XCTAssertTrue(neu.filtern([probe("eins", wert: "anders")]).weg.isEmpty)
        XCTAssertFalse(neu.offen(probe("eins", wert: "anders")))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("Testfrage"))
    }
    func testWischenIstKeineAntwort() {
        var stand = Kartenstatus()
        let karte = probe("eins")
        stand.weglegen(karte)
        XCTAssertTrue(stand.filtern([karte]).offen.isEmpty)
        XCTAssertEqual(stand.filtern([karte, karte]).weg, [karte])
        XCTAssertTrue(stand.offen(probe("eins", wert: "neu")))
        stand.zurueckholen()
        XCTAssertEqual(stand.filtern([karte]).offen, [karte])
        stand.erledigen(karte)
        stand.zurueckholen()
        XCTAssertFalse(stand.offen(karte))
    }
}
