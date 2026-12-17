import XCTest
@testable import Butler

final class LesevorschauTests: XCTestCase {
    func testNurAufWunsch() {
        var v = Lesevorschau()
        v.umschalten()
        XCTAssertTrue(v.zeilen.isEmpty)
        v.oeffnen(.bank)
        XCTAssertTrue(v.zeilen.isEmpty)
        v.umschalten()
        XCTAssertEqual(v.zeilen.map { $0.id }, ["Verfügbar"])
        v.oeffnen(.auto)
        XCTAssertTrue(v.zeilen.isEmpty)
        v.umschalten()
        XCTAssertEqual(v.zeilen.map { $0.id }, ["Reichweite", "Ladestand"])
    }

    func testPauseUndTrennungBlendenAus() {
        var v = Lesevorschau()
        for dienst in Lesevorschau.Dienst.allCases {
            v.oeffnen(dienst)
            v.umschalten()
            v.pause()
            v.umschalten()
            XCTAssertTrue(v.zeilen.isEmpty)
            v.pause()
            XCTAssertTrue(v.zeilen.isEmpty)
            v.umschalten()
            XCTAssertFalse(v.zeilen.isEmpty)
            v.trennen()
            XCTAssertEqual(v, Lesevorschau())
        }
    }
}
