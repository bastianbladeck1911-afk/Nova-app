// Baut Nachrichten nach dem Vertrag und liest die Antworten (Auftrag 006). ENTWURF, ungebaut.
// Diese Klasse entscheidet nichts: Sie verpackt, unterschreibt, sendet und zeigt die Antwort.
import Foundation

enum ButlerFehler: Error {
    case abgelehnt(Grund)
}

@MainActor
final class Butler: ObservableObject {
    @Published var bericht: Bericht?
    @Published var freigaben: [FreigabeEintrag] = []
    @Published var letzterGrund: Grund = .ok

    private let verbindung: Verbindung
    private var geraet = ""        // Kennung nach dem Anmelden; im Gerüst nicht dauerhaft gespeichert
    private var zaehler = 0        // laufende Nummer; in Teil 2 dauerhaft und nie rückwärts

    init(verbindung: Verbindung = UebungsVerbindung()) {
        self.verbindung = verbindung
    }

    /// Verpackt einen Inhalt als Körper-Text und unterschreibt genau diesen Text.
    func packen<Inhalt: Codable>(_ art: NachrichtArt, _ inhalt: Inhalt, mit schluessel: SchluesselArt, anzeige: String = "") throws -> Nachricht {
        zaehler += 1
        let koerper = Koerper(v: Vertrag.version, art: art, geraet: geraet, zaehler: zaehler, schluessel: schluessel, inhalt: inhalt)
        let text = String(decoding: try JSONEncoder().encode(koerper), as: UTF8.self)
        let unterschrift = try Schluesselbund.unterschreiben(text, mit: schluessel, anzeige: anzeige)
        return Nachricht(koerper: text, unterschrift: unterschrift.map { String(format: "%02x", $0) }.joined())
    }

    private func frage<Inhalt: Codable, Daten: Decodable>(_ art: NachrichtArt, _ inhalt: Inhalt, mit schluessel: SchluesselArt = .geraet,
                                                          anzeige: String = "") async throws -> Daten {
        let antwort = try await verbindung.sende(try packen(art, inhalt, mit: schluessel, anzeige: anzeige))
        let kopf = try JSONDecoder().decode(AntwortKopf.self, from: antwort)
        letzterGrund = kopf.grund
        guard kopf.ok else { throw ButlerFehler.abgelehnt(kopf.grund) }
        return try JSONDecoder().decode(AntwortDaten<Daten>.self, from: antwort).daten
    }

    func anmelden(code: String) async throws {
        let oeffentlichGeraet = try Schluesselbund.anlegen(.geraet).base64EncodedString()
        let oeffentlichFreigabe = try Schluesselbund.anlegen(.freigabe).base64EncodedString()
        let inhalt = GeraetAnmelden(code: code, geraet_art: .iphone, schluessel_geraet: oeffentlichGeraet, schluessel_freigabe: oeffentlichFreigabe)
        let angemeldet: Angemeldet = try await frage(.geraetAnmelden, inhalt)
        geraet = angemeldet.geraet
    }

    func berichtHolen() async throws {
        bericht = try await frage(.berichtHolen, Leer())
    }

    func freigabenHolen() async throws {
        let liste: Freigaben = try await frage(.freigabenHolen, Leer())
        freigaben = liste.freigaben
    }

    func auftrag(_ text: String, gesprochen: Bool) async throws {
        let _: Angenommen = try await frage(.auftrag, Auftrag(text: text, eingabe: gesprochen ? "sprache" : "text"))
    }

    /// Ja oder Nein zu genau einer Frage. Ein Ja wird mit dem Freigabe-Schlüssel unterschrieben; dabei verlangt das
    /// iPhone Face ID. Ein Ja gibt es nur hier in der App, nie aus einer Mitteilung.
    func antworten(_ eintrag: FreigabeEintrag, ja: Bool) async throws {
        let inhalt = FreigabeAntwort(nummer: eintrag.nummer, pruefwert: eintrag.pruefwert, entscheidung: ja ? "ja" : "nein",
                                     nachweis: ja ? "face_id" : "keiner", quelle: "app", einmalwert: eintrag.einmalwert)
        let _: Entschieden = try await frage(.freigabeAntwort, inhalt, mit: ja ? .freigabe : .geraet, anzeige: eintrag.was)
        freigaben.removeAll { $0.nummer == eintrag.nummer }
    }

    func nachVorne() async throws {
        let _: Vorne = try await frage(.nachVorne, Leer())
    }
}
