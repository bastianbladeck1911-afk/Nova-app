import XCTest
@testable import Butler

final class TageslaborTests: XCTestCase {
    func testEroeffnungsstandIstNichtTagEins() {
        let punkte = ["16.12.2026", "17.12.2026"]
        XCTAssertEqual(LaborRechnung.versuchstag(von: punkte[0], bis: punkte[1], punkte: punkte), 1)
        XCTAssertEqual(LaborRechnung.versuchstag(von: punkte[0], bis: "01.01.2027", punkte: punkte + ["01.01.2027"]), 16)
        XCTAssertNil(LaborRechnung.versuchstag(von: "01.01.2025", bis: punkte[1], punkte: punkte))
    }

    func testVerlustUndGewinnSeitNeustart() {
        XCTAssertEqual(LaborRechnung.unterschied(200), "Unverändert seit Tag 1")
        XCTAssertEqual(LaborRechnung.unterschied(193.12), "−6,88 € seit Tag 1")
        XCTAssertEqual(LaborRechnung.unterschied(211.8), "+11,80 € seit Tag 1")
    }

    func testFehlendeTageUndGekuerzteKurveAuseinanderhalten() {
        XCTAssertNil(LaborRechnung.zeitreihe(tag: 1, anzahl: 2))
        XCTAssertNil(LaborRechnung.zeitreihe(tag: 39, anzahl: 40))
        XCTAssertTrue(LaborRechnung.zeitreihe(tag: 4, anzahl: 4)?.hasPrefix("Es fehlen") == true)
        XCTAssertTrue(LaborRechnung.zeitreihe(tag: 55, anzahl: 40)?.contains("ausgewählte Tage") == true)
    }

    func testNurBotsHabenLernsatz() {
        for name in ["Trend", "Momentum"] {
            XCTAssertEqual(LaborRechnung.gelernt(name)?.filter { $0 == "." }.count, 1)
        }
        XCTAssertNil(LaborRechnung.gelernt("Halten"))
        XCTAssertNil(LaborRechnung.gelernt("Nichtstun"))
    }
}
