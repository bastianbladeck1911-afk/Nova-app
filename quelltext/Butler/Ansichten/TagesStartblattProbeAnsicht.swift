#if DEBUG && APP_TESTS && targetEnvironment(simulator)
import SwiftUI

private struct StartblattOhneDienst: Verbindung {
    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        throw URLError(.notConnectedToInternet)
    }
}

/// Nur die echte View in einer fiktiven, temporären Mappe prüfen; keine echte Kopplung.
@MainActor
struct TagesStartblattProbeAnsicht: View {
    @StateObject private var mappe = Self.erzeugeMappe()
    @StateObject private var nova = Nova(simuliertMit: StartblattOhneDienst())

    private static func erzeugeMappe() -> Tagesmappe {
        let mappe = Tagesmappe(simulatorStartblattProbe: true)
        mappe.laden()
        precondition(mappe.bereit)
        let jetzt = Date()
        for (i,titel) in ["Testaufgabe A","Testaufgabe B","Testaufgabe C","Testaufgabe D"].enumerated() {
            let zeile = Tagesaufgabe(titel: titel, faellig: jetzt.addingTimeInterval(-Double(4-i)*3600))
            precondition(mappe.speichern(zeile))
        }
        return mappe
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                TagesStartblatt(jetzt: Date())
                    .padding(16)
            }
            .navigationTitle("Startblatt · Probe")
        }
        .environmentObject(mappe)
        .environmentObject(nova)
        .task { await nova.anmelden() }
    }
}
#else
#error("Ausschließlich als Simulatorprobe verwendbar")
#endif
