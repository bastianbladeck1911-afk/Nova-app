import XCTest
import LocalAuthentication
@testable import Butler

/// Prüft die Weitergabe des iOS-Kontexts. Kein Schlüsselzugriff und keine biometrische Anfrage.
final class HausAnmeldungTests: XCTestCase {
    func testHausNutztNurDenBestaetigtenKontextOhneDialog() throws {
        let anmeldung = HausAnmeldung()
        func schalten() throws -> LAContext? {
            try anmeldung.fuerNachricht(.hausSchalten, mit: .freigabe, geraet: "A", sitzung: "eins")
        }
        XCTAssertThrowsError(try schalten())
        let start = try XCTUnwrap(anmeldung.fuerNachricht(.basisStart, mit: .freigabe,
                                                         geraet: "A", sitzung: nil))
        XCTAssertFalse(start.interactionNotAllowed)
        XCTAssertThrowsError(try schalten())
        try anmeldung.bestaetigen(geraet: "A", sitzung: "eins")
        for _ in 0..<4 {
            let naechster = try XCTUnwrap(schalten())
            XCTAssertTrue(naechster === start)
            XCTAssertTrue(naechster.interactionNotAllowed)
        }
        anmeldung.beenden()
        XCTAssertThrowsError(try schalten())
        let neu = try XCTUnwrap(anmeldung.fuerNachricht(.basisStart, mit: .freigabe,
                                                       geraet: "A", sitzung: nil))
        XCTAssertFalse(neu === start)
        XCTAssertFalse(neu.interactionNotAllowed)
        XCTAssertThrowsError(try schalten())
    }

    func testHausKontextBleibtAnGeraetUndSitzungGebunden() throws {
        let anmeldung = HausAnmeldung()
        XCTAssertThrowsError(try anmeldung.bestaetigen(geraet: "A", sitzung: "eins"))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.basisStart, mit: .geraet, geraet: "A", sitzung: nil))
        _ = try anmeldung.fuerNachricht(.basisStart, mit: .freigabe, geraet: "A", sitzung: nil)
        XCTAssertThrowsError(try anmeldung.bestaetigen(geraet: "B", sitzung: "eins"))
        XCTAssertThrowsError(try anmeldung.bestaetigen(geraet: "A", sitzung: ""))
        try anmeldung.bestaetigen(geraet: "A", sitzung: "eins")
        XCTAssertThrowsError(try anmeldung.bestaetigen(geraet: "A", sitzung: "zwei"))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.basisStart, mit: .freigabe, geraet: "A", sitzung: nil))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.hausSchalten, mit: .freigabe, geraet: "A", sitzung: "zwei"))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.hausSchalten, mit: .freigabe, geraet: "A", sitzung: nil))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.hausSchalten, mit: .freigabe, geraet: "B", sitzung: "eins"))
        XCTAssertThrowsError(try anmeldung.fuerNachricht(.hausSchalten, mit: .geraet, geraet: "A", sitzung: "eins"))
    }

    func testAndereFreigabenErhaltenNieDenHausKontext() throws {
        let anmeldung = HausAnmeldung()
        _ = try anmeldung.fuerNachricht(.basisStart, mit: .freigabe, geraet: "A", sitzung: nil)
        try anmeldung.bestaetigen(geraet: "A", sitzung: "eins")
        for art in [NachrichtArt.frageAntwort, .auftragAntwort, .browserStart, .basisAendern,
                    .vorschlagAntwort, .hausHolen, .chatSenden] {
            XCTAssertNil(try anmeldung.fuerNachricht(art, mit: .freigabe, geraet: "A", sitzung: "eins"))
        }
    }
}
