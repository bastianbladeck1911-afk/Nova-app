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

// Nur fiktive Antwortpakete, kein Transport, keine Kalender-/Push-Daten.
private struct MorgenProbeLeitung: Verbindung {
    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        let wert = try JSONSerialization.jsonObject(with: Data(nachricht.koerper.utf8)) as? [String: Any]
        let text: String
        switch wert?["art"] as? String {
        case "basis_anfrage": text = #"{"ok":true,"grund":"ok","daten":{"anfang":"probe"}}"#
        case "basis_start", "basis_lesen":
            text = #"{"ok":true,"grund":"ok","daten":{"sitzung":"probe","beleg":"eins","konten":[],"andere":[],"aufgaben":[],"aufgabenVersion":1,"folgeAufgaben":1,"anbieter":"kurz","ruhe":"normal","hinweis":"","verbrauch":0,"grenze":5,"kosten":0,"sicherung":false,"still":true}}"#
        case "verlauf_holen": text = #"{"ok":true,"grund":"ok","daten":{"beitraege":[],"mehr":false}}"#
        case "fragen_holen": text = #"{"ok":true,"grund":"ok","daten":{"fragen":[],"auftraege":[],"abschluesse":[]}}"#
        default: throw URLError(.notConnectedToInternet)
        }
        return Data(text.utf8)
    }
}

/// Frische, leere Tagesmappe ohne Schlüsselbund, reale Verbindung oder Kalenderauswahl.
@MainActor
struct KompassEinwurfProbe: View {
    @StateObject private var mappe = Tagesmappe(simulatorStartblattProbe: true)
    @StateObject private var nova = Nova(simuliertMit: MorgenProbeLeitung())
    var body: some View {
        NavigationStack {
            if nova.basis != nil && mappe.bereit {
                KompassStart(menue: {})
            } else {
                ProgressView()
            }
        }
        .environmentObject(mappe)
        .environmentObject(nova)
        .task {
            mappe.laden()
            await nova.anmelden()
        }
    }
}

@MainActor
struct MorgenKarteProbeAnsicht: View {
    @StateObject private var mappe = Tagesmappe(simulatorStartblattProbe: true)
    @StateObject private var nova = Self.neueNova()
    @StateObject private var sprecher = Sprecher()
    @StateObject private var zuhoerer = Zuhoerer()
    @State private var stunde = 6

    private static func neueNova() -> Nova {
        let id = "Morgenprobe" + UUID().uuidString
        let datei = try! Aufgabenbuch.datei(id)
        // Ein absichtlich unlesbarer, ausschließlich synthetischer Aufgabenstand.
        try! Data("kaputt".utf8).write(to: datei)
        return Nova(simuliertMit: MorgenProbeLeitung(), testbindung: id)
    }
    private var uhr: Date {
        Calendar.current.date(bySettingHour: stunde, minute: 10, second: 0, of: Date())!
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                Button("Probeuhr wechseln") { stunde = stunde == 6 ? 23 : 6 }
                    .accessibilityIdentifier("morgen-probe-uhr")
                Text("Probeuhr: \(stunde) Uhr").accessibilityIdentifier("morgen-probe-stunde")
                MorgenKarte(probeZeit: uhr)
            }
            .navigationTitle("Tageskarte · Probe")
            .navigationDestination(for: MeineSeite.self) { seite in
                FundamentAnsicht(seite: seite)
            }
        }
        .environmentObject(mappe)
        .environmentObject(nova)
        .environmentObject(sprecher)
        .environmentObject(zuhoerer)
        .task {
            mappe.laden()
            if mappe.plan.punkte.isEmpty {
                precondition(mappe.speichern(Tagesaufgabe(titel: "Ganztagesprobe", faellig: Date().addingTimeInterval(-86_400))))
            }
            await nova.anmelden()
        }
    }
}

#elseif APP_TESTS
#error("Ausschließlich als Simulatorprobe verwendbar")
#endif
