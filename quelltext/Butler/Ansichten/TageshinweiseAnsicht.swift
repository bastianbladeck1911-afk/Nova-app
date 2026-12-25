import SwiftUI
import UIKit

struct TageshinweiseAnsicht: View {
    @ObservedObject private var dienst = Tageshinweise.gemeinsam
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.openURL) private var oeffnen
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        List {
            Section {
                Toggle("An Aufgaben erinnern", isOn: Binding(
                    get: { dienst.aktiv },
                    set: { an in
                        if an { Task { await dienst.erlauben(mappe) } }
                        else { dienst.ausschalten() }
                    }
                ))
                .disabled(dienst.fragt || (!dienst.aktiv && !mappe.bereit))
                .accessibilityIdentifier("tageshinweise-aktiv")
                if dienst.fragt { ProgressView() }
                if dienst.gesperrt {
                    Text("Mitteilungen sind auf diesem iPhone aus.")
                    Button("iPhone-Einstellungen öffnen") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { oeffnen(url) }
                    }
                }
                if dienst.fehler {
                    Text("Das iPhone konnte die Erinnerungen nicht vollständig einrichten.")
                    Button("Erneut versuchen") { Task { await dienst.erlauben(mappe) } }
                }
                if !mappe.bereit { Text("Dein Tagesplan ist gerade nicht verfügbar.") }
            } footer: {
                Text("Das iPhone erinnert dich an Fristen und an Aufgaben, die du auf später gelegt hast. Auf dem Sperrbildschirm erscheint nur ein allgemeiner Hinweis. Für diese Hinweise verlassen keine Aufgabendaten das iPhone.")
            }
            .listRowBackground(farbe.flaeche)

            if dienst.aktiv && mappe.bereit {
                Section {
                    Picker("Frühestens", selection: stunde(\.ab)) {
                        ForEach(5...14, id: \.self) { Text("\($0) Uhr").tag($0) }
                    }
                    Picker("Ruhe ab", selection: stunde(\.bis)) {
                        ForEach(15...23, id: \.self) { Text("\($0) Uhr").tag($0) }
                    }
                    TimelineView(.everyMinute) { zeit in
                        let pausiert = dienst.fenster.pauseSeit.map {
                            Calendar.current.isDate($0, inSameDayAs: zeit.date)
                        } ?? false
                        Button(pausiert ? "Pause beenden" : "Bis morgen pausieren") {
                            var neu = dienst.fenster
                            neu.pauseSeit = pausiert ? nil : Date()
                            dienst.aendern(neu, plan: mappe.plan)
                        }
                    }
                } header: {
                    Text("Wann darf ich dich erinnern?").textCase(nil)
                } footer: {
                    Text("Während der Ruhezeit oder eines laufenden Fokus warte ich mit dem Hinweis. Deine Fristen bleiben bestehen. Hinweise kurz hintereinander fasse ich zusammen. Beim Öffnen und nach jeder Änderung plane ich bis zu 32 Hinweise im Voraus.")
                }
                .listRowBackground(farbe.flaeche)
            }
        }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .foregroundStyle(farbe.tinte)
        .navigationTitle("Erinnerungen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func stunde(_ feld: WritableKeyPath<Hinweisfenster, Int>) -> Binding<Int> {
        Binding(get: { dienst.fenster[keyPath: feld] }, set: { wert in
            var neu = dienst.fenster
            neu[keyPath: feld] = wert
            dienst.aendern(neu, plan: mappe.plan)
        })
    }
}
