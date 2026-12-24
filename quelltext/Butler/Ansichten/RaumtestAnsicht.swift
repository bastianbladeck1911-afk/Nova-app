#if APP_TESTS && targetEnvironment(simulator)
import SwiftUI

/// Im Bedienungstest bleibt jeder Aufruf in dieser erfundenen Wohnung.
struct RaumtestAnsicht: View {
    @StateObject private var nova = Nova(simuliertMit: RaumtestLeitung(), raumUhr: {
        Date(timeIntervalSince1970: 86400 + 12 * 3600)
    })

    var body: some View {
        NavigationStack {
            if nova.basis != nil {
                HausAnsicht()
                    .navigationBarTitleDisplayMode(.inline)
            } else {
                ProgressView().task { await nova.anmelden() }
            }
        }
        .environmentObject(nova)
    }
}

private final class RaumtestLeitung: Verbindung {
    private var licht = ["fenster": true, "sofa": false, "tisch": false, "herd": true, "bett": false]

    private func lampe(_ name: String) -> String {
        #"{"kennung":"\#(name)","name":"\#(name.capitalized)","art":"licht","an":\#(licht[name] == true),"helligkeit":60,"erreichbar":true}"#
    }

    private func raum(_ name: String, _ namen: [String]) -> String {
        #"{"name":"\#(name)","geraete":[\#(namen.map(lampe).joined(separator: ","))]}"#
    }

    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        let roh = Data(nachricht.koerper.utf8)
        let kopf = try JSONDecoder().decode(Koerper<Leer>.self, from: roh)
        let daten: String
        switch kopf.art {
        case .basisAnfrage:
            daten = #"{"anfang":"probe"}"#
        case .basisStart:
            daten = #"{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true,"hausFest":true}"#
        case .verlaufHolen:
            daten = #"{"beitraege":[],"mehr":false}"#
        case .fragenHolen:
            daten = #"{"fragen":[]}"#
        case .hausHolen:
            let raeume = [raum("Schlafen", ["bett"]), raum("Essen", ["tisch"]), raum("Küche", ["herd"]),
                          raum("Wohnen", ["fenster", "sofa"])].joined(separator: ",")
            daten = #"{"raeume":[\#(raeume)],"hinweis":"","lampen_ohne_nachfrage":false}"#
        case .hausSchalten:
            let befehl = try JSONDecoder().decode(Koerper<HausSchalten>.self, from: roh).inhalt
            guard kopf.schluessel == .freigabe, licht[befehl.kennung] != nil,
                  [.an, .aus].contains(befehl.aktion), befehl.wert == 0 else {
                throw URLError(.badServerResponse)
            }
            licht[befehl.kennung] = befehl.aktion == .an
            daten = #"{"geraet":\#(lampe(befehl.kennung))}"#
        default:
            throw URLError(.unsupportedURL)
        }
        return Data(("{\"ok\":true,\"grund\":\"ok\",\"daten\":" + daten + "}").utf8)
    }
}
#endif
