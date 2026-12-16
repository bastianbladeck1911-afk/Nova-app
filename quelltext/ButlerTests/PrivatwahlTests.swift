import XCTest
@testable import Butler

final class PrivatwahlTests: XCTestCase {
    func testStandardBleibtVollstaendigLeer() {
        let w = Privatwahl()
        XCTAssertFalse(w.aktiv)
        XCTAssertFalse(w.anServer)
        XCTAssertFalse(w.termineFreigegeben)
        XCTAssertFalse(w.listenFreigegeben)
    }

    func testQuellenGetrenntUndEindeutig() throws {
        var w = Privatwahl()
        w.listen = ["nur-diese-liste"]
        XCTAssertTrue(w.aktiv)
        XCTAssertFalse(w.termineFreigegeben)
        XCTAssertFalse(w.anServer)
        XCTAssertEqual(try JSONDecoder().decode(Privatwahl.self, from: JSONEncoder().encode(w)), w)
    }

    func testAblaufGetrennt() {
        let d = Date(timeIntervalSince1970: 86400)
        var w = Privatwahl()
        w.listen = ["Liste"]
        w.kalender = ["Kalender"]
        w.anServer = true
        w.kalenderBis = d
        w.listenBis = d.addingTimeInterval(60)
        XCTAssertTrue(w.geprueft(am: d).kalender.isEmpty)
        XCTAssertTrue(w.geprueft(am: d).anServer)
        XCTAssertFalse(w.geprueft(am: d.addingTimeInterval(60)).anServer)
        XCTAssertEqual(Leser.einzeilig("Probe\nEintrag"), "Probe Eintrag")
    }

    func testAblageAntwort() throws {
        let antwort = try JSONDecoder().decode(TagesblickAblage.self, from: Data(#"{"gespeichert":true}"#.utf8))
        XCTAssertTrue(antwort.gespeichert)
    }
}