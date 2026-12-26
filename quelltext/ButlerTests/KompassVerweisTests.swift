import XCTest
@testable import Butler

final class KompassVerweisTests: XCTestCase {
    func testEingangNurMitEigenerWebAdresse() {
        let ziel = "https://kompass.beispiel.chatgpt.site/eingang"
        for pfad in ["", "/", "/eingang", "/eingang/"] {
            XCTAssertEqual(KompassVerweis.pruefen(" https://kompass.beispiel.chatgpt.site" + pfad + " ")?.absoluteString, ziel)
        }
    }
    func testEingangLehntFremdeZieleUndAnmeldeparameterAb() {
        for falsch in ["", "http://nova.chatgpt.site", "https://chatgpt.site", "https://nova.chatgpt.site.invalid", "https://nova.chatgpt.site:8", "https://user@nova.chatgpt.site", "https://nova.chatgpt.site/pfad", "https://nova.chatgpt.site?x", "https://nova.chatgpt.site/#abc", "https://nova..chatgpt.site"] {
            XCTAssertNil(KompassVerweis.pruefen(falsch))
        }
    }
}
