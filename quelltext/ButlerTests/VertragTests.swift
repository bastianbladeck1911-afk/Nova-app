// Tests der App gegen den Vertrag (Auftrag 006). ENTWURF, ungebaut: laufen erst in der Bauumgebung (Teil 2).
import XCTest
@testable import Butler

final class VertragTests: XCTestCase {
    func testKoerperTraegtDieFelderDesVertrags() throws {
        let koerper = Koerper(v: Vertrag.version, art: .auftrag, geraet: "uebung", zaehler: 1, schluessel: .geraet,
                              inhalt: Auftrag(text: "Übung", eingabe: "text"))
        let felder = try JSONSerialization.jsonObject(with: JSONEncoder().encode(koerper)) as? [String: Any]
        XCTAssertEqual(Set(felder?.keys.map { $0 } ?? []), ["v", "art", "geraet", "zaehler", "schluessel", "inhalt"])
        XCTAssertEqual(felder?["art"] as? String, "auftrag")
    }

    func testAblehnungWirdGelesen() throws {
        let antwort = Data(#"{"ok":false,"grund":"nur_face_id","daten":{}}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(AntwortKopf.self, from: antwort).grund, .nurFaceId)
    }
}
