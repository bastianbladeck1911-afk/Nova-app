import XCTest
@testable import Butler

final class PostTests: XCTestCase {
    func testBeideTestpostfaecher() async throws {
        for quelle in PostQuelle.allCases {
            let post = PostLeser.probe(quelle)
            let liste = try await post.eingang()
            XCTAssertEqual(liste.count, 1)
            let brief = try XCTUnwrap(liste.first)
            XCTAssertTrue(brief.ungelesen)
            XCTAssertEqual(brief.von, "Testbibliothek")
            let text = try await post.lesen(brief)
            XCTAssertTrue(text.contains("abholbereit"))
            let danach = try await post.eingang()
            XCTAssertEqual(liste, danach)
        }
    }

    func testKeineFremdenPfade() throws {
        for anbieter in PostQuelle.allCases {
            for id in ["", "../fremd", "%2e", "x/y", "x?y", "x#abc"] {
                XCTAssertThrowsError(try PostAbfrage.inhalt(id).teile(anbieter))
            }
            let teile = try PostAbfrage.eingang.teile(anbieter)
            XCTAssertTrue(teile.0.contains("me/"))
            XCTAssertFalse(teile.0.contains("send"))
        }
        XCTAssertThrowsError(try PostAbfrage.kopf("probe").teile(.outlook))
    }

    func testKeineAktivenInhalte() async throws {
        let b = PostBrief(id: "probe", von: "", betreff: "", datum: nil, ungelesen: true, vorschau: "")
        let post = PostLeser(quelle: .outlook) { _ in
            Data(#"{"id":"probe","body":{"contentType":"html","content":"<script>fremd</script>"}}"#.utf8)
        }
        let text = try await post.lesen(b)
        XCTAssertFalse(text.contains("fremd"))
        XCTAssertTrue(text.contains("Klartext"))
    }

    func testFremdeAntwortUndFehler() async {
        let post = PostLeser(quelle: .gmail) { _ in Data("{}".utf8) }
        do { _ = try await post.eingang(); XCTFail() } catch {}
        let leer = PostLeser(quelle: .gmail) { _ in Data(#"{"resultSizeEstimate":0}"#.utf8) }
        let liste = try? await leer.eingang()
        XCTAssertEqual(liste, [])
    }
}