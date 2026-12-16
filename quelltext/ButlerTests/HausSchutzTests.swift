import XCTest
@testable import Butler

final class HausSchutzTests: XCTestCase {
    private func testpunkt(_ art: HausArt) -> Kachel {
        Kachel(kennung: "probe", name: "Test", art: art, an: false, helligkeit: nil, erreichbar: true)
    }
    func testNurLichtUndGepruefteSzenen() throws {
        let tag = Date(timeIntervalSince1970: 86400 + 12 * 3600)
        let nacht = Date(timeIntervalSince1970: 86400)
        let an = Schaltwunsch(aktion: .an, wert: 0)
        let szene = Schaltwunsch(aktion: .ausloesen, wert: 0)
        XCTAssertTrue(HausRegeln.freigegeben(testpunkt(.licht), an, zur: tag))
        XCTAssertTrue(HausRegeln.freigegeben(testpunkt(.szene), szene, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.steckdose), an, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.licht), szene, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.szene), an, zur: tag))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.licht), an, zur: nacht))
        XCTAssertFalse(HausRegeln.freigegeben(testpunkt(.szene), szene, zur: nacht))
    }
}