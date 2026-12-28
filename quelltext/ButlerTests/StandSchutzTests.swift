import XCTest
@testable import Butler

final class StandSchutzTests: XCTestCase {
    private let a = #"{"platz":"a","titel":"Blumen","status":"offen","ergebnis":"","quelle":"","anbieter":"","fassung":"eins"}"#
    private let b = #"{"platz":"b","titel":"Brot","status":"offen","ergebnis":"","quelle":"","anbieter":"","fassung":"zwei"}"#

    private func daten(_ folge: Int?, _ aufgaben: [String]) -> String {
        let version = folge.map { #""aufgabenVersion":1,"folgeAufgaben":\#($0),"# } ?? ""
        return #"{"sitzung":"probe","beleg":"stand","konten":[],"andere":[],\#(version)"aufgaben":[\#(aufgaben.joined(separator: ","))],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}"#
    }

    private func basis(_ folge: Int, _ aufgaben: [String]) throws -> MeineBasis {
        try JSONDecoder().decode(MeineBasis.self, from: Data(daten(folge, aufgaben).utf8))
    }

    func testGleicheFolgeErlaubtNeueReihenfolgeAberKeineAnderenInhalte() throws {
        var buch = Aufgabenbuch()
        XCTAssertThrowsError(try buch.laden(basis(-1, [])))
        try buch.laden(basis(0, [a, b]))
        try buch.laden(basis(0, [b, a]))
        let vorher = buch
        let geaendert = b.replacingOccurrences(of: "Brot", with: "Wasser")
        for antwort in [[a], [b, b], [a, geaendert], [a, b.replacingOccurrences(of: "zwei", with: "drei")]] {
            XCTAssertThrowsError(try buch.laden(basis(0, antwort)))
            XCTAssertEqual(buch, vorher)
        }
        try buch.laden(basis(1, [a, geaendert]))
        XCTAssertEqual(buch.liste.last?.titel, "Wasser")
        XCTAssertThrowsError(try buch.laden(basis(0, [a, b])))
        XCTAssertEqual(buch.revision, 1)
    }

    func testBelegBeiGleicherFolgeErsetztNurDenOffenenPosten() throws {
        var buch = Aufgabenbuch()
        try buch.laden(basis(1, [a, b]))
        let alt = try XCTUnwrap(buch.liste.first)
        XCTAssertTrue(buch.abhaken(alt))
        let nr = try XCTUnwrap(buch.ausgang.first?.nummer)
        let fertig = a.replacingOccurrences(of: "offen", with: "fertig").replacingOccurrences(of: "eins", with: "drei")
        // Nach dem Neustart kommt die neue Liste vor der Belegantwort.
        try buch.laden(basis(2, [fertig, b]))
        let vorher = buch
        XCTAssertThrowsError(try buch.laden(basis(1, [fertig, b]), abschliessen: nr))
        XCTAssertThrowsError(try buch.laden(basis(2, [fertig]), abschliessen: nr))
        XCTAssertEqual(buch, vorher)
        try buch.laden(basis(2, [fertig, b]), abschliessen: nr)
        XCTAssertFalse(buch.offen)
        XCTAssertEqual(buch.liste.first?.version, "drei")
    }

    #if APP_TESTS && targetEnvironment(simulator)
    private final class Leitung: Verbindung {
        var antworten: [String] = []
        func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
            guard !antworten.isEmpty else { throw URLError(.badServerResponse) }
            return Data(antworten.removeFirst().utf8)
        }
    }

    private func antwort(_ folge: Int?, _ aufgaben: [String]) -> String {
        #"{"ok":true,"grund":"ok","daten":\#(daten(folge, aufgaben))}"#
    }

    private func anmeldung(_ antwort: String) -> [String] {
        [#"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#, antwort,
         #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#,
         #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[]}}"#]
    }

    @MainActor
    func testRuecksprungBeiAnmeldungAktualisierungUndAbgelaufenemBeleg() async throws {
        let id = UUID().uuidString
        let ort = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at: ort) }
        var buch = Aufgabenbuch()
        try buch.laden(basis(2, [a, b]))
        try buch.speichern(ort)
        let leitung = Leitung()
        let app = Nova(simuliertMit: leitung, testbindung: id)
        leitung.antworten = anmeldung(antwort(1, [a]))
        await app.anmelden()
        XCTAssertNotNil(app.basis)
        XCTAssertNil(app.aufgabenstand)
        XCTAssertEqual(try Aufgabenbuch.lesen(ort), buch)

        for fehler in [antwort(1, [a]), antwort(2, []), antwort(nil, [])] {
            leitung.antworten = [antwort(2, [a, b]), fehler]
            let aktuell = await app.basisLaden()
            XCTAssertTrue(aktuell)
            XCTAssertEqual(app.aufgabenstand?.aufgaben.count, 2)
            let veraltet = await app.basisLaden()
            XCTAssertFalse(veraltet)
            XCTAssertNil(app.aufgabenstand)
            XCTAssertEqual(try Aufgabenbuch.lesen(ort), buch)
        }
        leitung.antworten = [antwort(2, [a, b]), #"{"ok":false,"grund":"abgelaufen"}"#, antwort(1, [a])]
        await app.basisLaden()
        let plan = BasisPlan(try XCTUnwrap(app.aufgabenstand), "Pausieren?", "ki", "aus")
        let erfolg = await app.basisLaden(plan)
        XCTAssertFalse(erfolg)
        XCTAssertTrue(leitung.antworten.isEmpty)
        XCTAssertNil(app.aufgabenstand)
        XCTAssertEqual(try Aufgabenbuch.lesen(ort), buch)
    }

    @MainActor
    func testAlterDienstBleibtLesbarUndUnlesbareDateiWirdNichtErsetzt() async throws {
        let id = UUID().uuidString
        let ort = try Aufgabenbuch.datei(id)
        defer { try? FileManager.default.removeItem(at: ort) }
        let leitung = Leitung()
        let app = Nova(simuliertMit: leitung, testbindung: id)
        leitung.antworten = anmeldung(antwort(nil, [a]))
        await app.anmelden()
        XCTAssertEqual(app.aufgabenstand?.aufgaben.first?.titel, "Blumen")
        XCTAssertFalse(FileManager.default.fileExists(atPath: ort.path))
        let defekt = Data("unlesbar".utf8)
        try defekt.write(to: ort)
        leitung.antworten = [antwort(2, [])]
        let erfolg = await app.basisLaden()
        XCTAssertFalse(erfolg)
        XCTAssertNil(app.aufgabenstand)
        XCTAssertNil(app.ausstehendLokal)
        XCTAssertEqual(try Data(contentsOf: ort), defekt)
    }
    #endif
}
