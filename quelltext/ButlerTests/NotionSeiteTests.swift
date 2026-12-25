import XCTest
@testable import Butler

final class NotionSeiteTests: XCTestCase {
    let seite = "0123456789abcdef0123456789abcdef"

    func testNotionLesezeichenSpeichertNurKennung() throws {
        for link in [
            "https://app.notion.com/p/\(seite)?pvs=204",
            "https://www.notion.so/Kompass-\(seite.uppercased())?test=1#bereich",
            "https://notion.so/01234567-89ab-cdef-0123-456789abcdef"
        ] {
            let id = try XCTUnwrap(NotionSeite.kennung(aus: link))
            XCTAssertEqual(id, seite)
            XCTAssertEqual(NotionSeite.ziel(id)?.absoluteString, "https://app.notion.com/p/" + seite)
        }
    }

    func testNotionLesezeichenKeineFremdziele() {
        for link in ["https://notion.so.example.org/", "http://www.notion.so/", "https://x@notion.so/",
                     "https://example.org/?url=https://www.notion.so/", "notion://www.notion.so/"] {
            XCTAssertNil(NotionSeite.kennung(aus: link + seite))
        }
        XCTAssertNil(NotionSeite.ziel(seite + "?weiter"))
        XCTAssertNil(NotionSeite.ziel("../"))
    }
}
