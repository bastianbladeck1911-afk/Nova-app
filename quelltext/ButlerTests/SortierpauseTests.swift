import XCTest
@testable import Butler

final class SortierpauseTests: XCTestCase {
    func testKeinDoppelterStartUndNeustart() throws {
        let jetzt = Date(timeIntervalSince1970: 3600)
        var p = Sortierpause(text: "Probe", jetzt: jetzt)
        XCTAssertFalse(p.starten(jetzt))
        XCTAssertTrue(p.starten(p.ab))
        XCTAssertFalse(p.starten(p.ab))
        var wieder = try JSONDecoder().decode(Sortierpause.self, from: JSONEncoder().encode(p))
        XCTAssertFalse(wieder.starten(.distantFuture))
        wieder.ergebnis(nil, jetzt: jetzt)
        XCTAssertEqual(wieder.phase, .ungewiss)
        XCTAssertFalse(wieder.starten(.distantFuture))
    }

    func testWartenHatEinEnde() {
        var p = Sortierpause(text: "Probe", jetzt: Date())
        for _ in 0..<4 {
            XCTAssertTrue(p.starten(p.ab))
            p.ergebnis(Gedankenantwort(pause: true, punkte: [], frage: "", hinweis: "Pause"), jetzt: p.ab)
        }
        XCTAssertEqual(p.phase, .angehalten)
        XCTAssertFalse(p.starten(.distantFuture))
    }

    func testNurEindeutigePauseWiederholen() {
        let jetzt = Date(timeIntervalSince1970: 3600)
        var p = Sortierpause(text: "Probe", jetzt: jetzt)
        let erster = p.ab
        XCTAssertTrue(p.starten(erster))
        p.ergebnis(Gedankenantwort(pause: true, punkte: [], frage: "", hinweis: "Pause"), jetzt: erster)
        XCTAssertEqual(p.phase, .warten)
        XCTAssertFalse(p.starten(erster))
        XCTAssertGreaterThan(p.ab, erster)
        XCTAssertTrue(p.starten(p.ab))
        p.ergebnis(Gedankenantwort(punkte: [], frage: "Welcher Tag?", hinweis: ""), jetzt: p.ab)
        XCTAssertEqual(p.phase, .ergebnis)
        XCTAssertFalse(p.starten(.distantFuture))
    }
}