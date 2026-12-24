#if DEBUG && APP_TESTS && targetEnvironment(simulator)
import Foundation

enum SimulatorNetzsperre { static let aktiv = true }

private struct OhneDienst: Verbindung {
    func sende(_ nachricht: Nachricht, an adresse: String, fingerabdruck: String) async throws -> Data {
        throw URLError(.notConnectedToInternet)
    }
}

// Nur in der erzeugten Prüfkopie. Keine echte Kopplung, keine Anmeldung am Dienst.
@MainActor
func offlineStart(_ args: [String] = ProcessInfo.processInfo.arguments) -> Nova {
    let erst = args.contains("-erstprobe")
    precondition(erst != args.contains("-folgeprobe"))
    let bindung = "OfflineNeustart"
    do {
        let ort = try Aufgabenbuch.datei(bindung)
        var vorher = Aufgabenbuch()
        vorher.revision = 1
        vorher.liste = [Eigenstand(platz: "probe", titel: "Blumen gießen", status: "offen",
                                  tag: "", uhr: "", version: "eins")]
        if erst {
            precondition(!FileManager.default.fileExists(atPath: ort.path))
            try vorher.speichern(ort)
            let gelesen = try Aufgabenbuch.lesen(ort)
            precondition(gelesen == vorher)
        } else {
            let nachher = try Aufgabenbuch.lesen(ort)
            var ziel = vorher.liste[0]
            ziel.status = "fertig"
            precondition(nachher.liste == [ziel] && nachher.ausgang.count == 1)
            precondition(nachher.ausgang[0].ziel == ziel && nachher.ausgang[0].phase == "lokal")
        }
        // Dieselbe fiktive Binderkennung für den echten WurzelAnsicht-/Tagesmappe-Weg.
        Merker.probe = Kopplung(adresse: "", fingerabdruck: "", geraet: bindung, bestaetigt: true, laufnummer: 0)
        let mappe = Tagesmappe()
        mappe.laden()
        precondition(mappe.bereit)
        if erst {
            precondition(mappe.plan.punkte.isEmpty)
            precondition(mappe.speichern(Tagesaufgabe(titel: "Offline-Planprobe", faellig: Date().addingTimeInterval(-3600))))
        } else {
            precondition(mappe.plan.offen.map(\.titel) == ["Offline-Planprobe"])
        }
        mappe.schliessen()
        let n = Nova(simuliertMit: OhneDienst(), testbindung: bindung)
        // Synthetische Freigabe ausschließlich für diesen Prozess und die fiktive Liste.
        n.testPruefen = { $0 == "Gesicht" }
        return n
    } catch {
        fatalError("Prüfablage fehlt oder ist ungültig.")
    }
}
@MainActor
func simulatorStart() -> Nova {
    let args = ProcessInfo.processInfo.arguments
    if args.contains(where: { $0.hasPrefix("-umstellprobe-") }) {
        return umstellungProbeStart(args)
    }
    if args.contains("-erstprobe") || args.contains("-folgeprobe") {
        return offlineStart(args)
    }
    return Nova()
}
#elseif APP_TESTS
#error("Ausschließlich als Simulatorprobe verwendbar")
#endif
