#if APP_TESTS && targetEnvironment(simulator)
import SwiftUI

/// Eigene, vollständig lokale Startseite im Bedienungstest. Keine Kopplung und keine echten Daten.
struct KartentestAnsicht: View {
    @StateObject private var nova = Nova(simuliertMit: Kartenleitung())
    @StateObject private var sprecher = Sprecher()
    @StateObject private var zuhoerer = Zuhoerer()
    @StateObject private var mappe = Tagesmappe()
    @StateObject private var erlaubnisse = Erlaubnisse()

    var body: some View {
        NavigationStack {
            if nova.basis != nil {
                GespraechAnsicht(menueOeffnen: {}, zeigtMorgen: false)
                    .navigationDestination(for: GedankenZiel.self) { _ in Text("Probe") }
            } else {
                ProgressView().task { await nova.anmelden() }
            }
        }
        .environmentObject(nova)
        .environmentObject(sprecher)
        .environmentObject(zuhoerer)
        .environmentObject(mappe)
        .environmentObject(erlaubnisse)
    }
}

private struct Kartenleitung: Verbindung {
    private struct Kopf: Decodable { let art: NachrichtArt }

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        let kopf = try JSONDecoder().decode(Kopf.self, from: Data(nachricht.koerper.utf8))
        let daten: String
        switch kopf.art {
        case .basisAnfrage:
            daten = #"{"anfang":"probe"}"#
        case .basisStart:
            daten = #"{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}"#
        case .verlaufHolen:
            daten = #"{"beitraege":[],"mehr":false}"#
        case .fragenHolen:
            // Absichtlich immer dieselbe alte Antwortliste.
            daten = #"{"fragen":[{"kennung":"beispiel","text":"Soll ich den Wochenplan für die nächste Woche vorbereiten?","empfehlung":"Erst in Ruhe ansehen und dann entscheiden.","stufe":"einfach","pruefwert":"probe","laeuft_ab_in":600}]}"#
        case .frageAntwort:
            daten = #"{"entscheidung":"nein"}"#
        default:
            throw URLError(.unsupportedURL)
        }
        return Data(("{\"ok\":true,\"grund\":\"ok\",\"daten\":" + daten + "}").utf8)
    }
}
#endif
