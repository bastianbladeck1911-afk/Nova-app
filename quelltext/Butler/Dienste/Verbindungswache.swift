import SwiftUI
import Network

@MainActor
final class Verbindungswache: ObservableObject {
    @Published private(set) var verbunden: Bool?
    @Published private(set) var zurueck = 0
    private let monitor = NWPathMonitor()
    init() {
        monitor.pathUpdateHandler = { [weak self] pfad in
            let da = pfad.status == .satisfied
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.verbunden == false && da { self.zurueck += 1 }
                self.verbunden = da
            }
        }
        monitor.start(queue: DispatchQueue(label: "NovaWache"))
    }
    deinit { monitor.cancel() }
}

struct Betriebsanzeige: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var wache: Verbindungswache
    @EnvironmentObject private var mappe: Tagesmappe

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Betrieb und Kosten", systemImage: "gauge.with.dots.needle.67percent").font(.headline)
            LabeledContent("Netz am iPhone", value: wache.verbunden == true ? "Verfügbar" : wache.verbunden == false ? "Unterbrochen" : "Wird geprüft")
            LabeledContent("Erlaubte Zusatzkosten", value: "0 €")
            if let heute = nova.basis?.heute {
                Text("Heute auf diesem Gerät").font(.subheadline.weight(.semibold))
                LabeledContent("Sortierungen abgeschlossen", value: String(heute.karten))
                LabeledContent("Antworten mit Cedar", value: String(heute.cedar))
                LabeledContent("Abo-Pausen", value: String(heute.pausen))
                Text("Die Zahlen gelten für den neuen Wiederanlauf. Sie sind keine Abrechnung.").font(.footnote)
                if nova.basis?.luecke == true {
                    Text("Der Zähler konnte nicht alle Antworten erfassen.").font(.footnote)
                }
            }
            if let s = nova.basis {
                LabeledContent("Probeläufe", value: "\(s.verbrauch) von \(s.grenze)")
                LabeledContent("Kostenlimit für Probeläufe", value: Double(s.kosten) / 100, format: .currency(code: "EUR"))
            }
            Text("Das Sortieren nutzt dein Abo. Cedar nutzt freigegebenes Guthaben. Den tatsächlichen Restbetrag kann Nova hier nicht verlässlich anzeigen.").font(.footnote)
            if let pause = mappe.plan.pause {
                Text(pause.meldung).font(.footnote)
                LabeledContent(pause.hatBeleg ? "Abfragen zum Auftrag" : "Bisherige Wiederholungen",
                               value: String(pause.versuche))
                if pause.phase == .warten && pause.ab > Date() {
                    LabeledContent("Frühestens wieder") { Text(pause.ab, format: .dateTime.day().month().hour().minute()) }
                }
            }
            if !nova.abgleich.isEmpty { Text(nova.abgleich).font(.footnote) }
            Button("Stand neu laden") {
                Task {
                    await nova.auffrischen()
                    _ = await nova.basisLaden()
                    await nova.projekteLaden()
                }
            }.frame(minHeight: 44)
        }.padding().glas()
    }
}