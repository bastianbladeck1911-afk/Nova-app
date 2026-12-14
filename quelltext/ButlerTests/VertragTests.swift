// Tests der App gegen den Vertrag, Fassung 2 (Auftrag 025). Laufen am Mini-PC (tests/app025/pruefen.sh) und im Bau.
// Die ausführliche Probe gegen den echten Dienst ist die Kreuzprobe (tests/app025/kreuzprobe.py).
import Foundation
import XCTest
@testable import Butler

final class VertragTests: XCTestCase {
    func testKoerperTraegtDieFelderDesVertrags() {
        let koerper = Koerper(v: Vertrag.version, art: .chatSenden, geraet: "", zaehler: 1, schluessel: .geraet,
                              inhalt: ChatSenden(text: "Übung", eingabe: "text"))
        let daten = (try? JSONEncoder().encode(koerper)) ?? Data()
        let felder = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any]
        XCTAssertEqual(Set(felder?.keys.map { $0 } ?? []), ["v", "art", "geraet", "zaehler", "schluessel", "inhalt"])
        XCTAssertEqual(felder?["art"] as? String, "chat_senden")
        XCTAssertEqual(felder?["v"] as? Int, 2)
    }

    func testAblehnungWirdGelesen() {
        let antwort = Data(#"{"ok":false,"grund":"nur_face_id","daten":{}}"#.utf8)
        XCTAssertEqual((try? JSONDecoder().decode(AntwortKopf.self, from: antwort))?.grund, .nurFaceId)
    }

    /// Ein Wort, das die App nicht kennt, ist keine Antwort: Sie rät nicht.
    func testFremderGrundWirdNichtGelesen() {
        let antwort = Data(#"{"ok":true,"grund":"erfunden","daten":{}}"#.utf8)
        XCTAssertNil(try? JSONDecoder().decode(AntwortKopf.self, from: antwort))
    }
}
