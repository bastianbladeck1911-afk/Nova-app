import SwiftUI
import EventKit
import EventKitUI

private struct KalenderDialog: UIViewControllerRepresentable {
    let art: EKEntityType
    let bisher: Privatwahl
    let fertig: ([EKCalendar]?) -> Void

    final class Begleitung: NSObject, EKCalendarChooserDelegate {
        let speicher = EKEventStore()
        let antwort: ([EKCalendar]?) -> Void
        init(_ antwort: @escaping ([EKCalendar]?) -> Void) { self.antwort = antwort }
        func calendarChooserDidFinish(_ chooser: EKCalendarChooser) {
            antwort(Array(chooser.selectedCalendars))
        }
        func calendarChooserDidCancel(_ chooser: EKCalendarChooser) { antwort(nil) }
    }
    func makeCoordinator() -> Begleitung { Begleitung(fertig) }
    func makeUIViewController(context: Context) -> UINavigationController {
        let store = context.coordinator.speicher
        let wahl = EKCalendarChooser(selectionStyle: .multiple, displayStyle: .writableCalendarsOnly,
                                     entityType: art, eventStore: store)
        wahl.showsDoneButton = true
        wahl.showsCancelButton = true
        wahl.selectedCalendars = Set(bisher.erlaubt(art, in: store))
        wahl.delegate = context.coordinator
        return UINavigationController(rootViewController: wahl)
    }
    func updateUIViewController(_ view: UINavigationController, context: Context) {}
}

struct PrivatwahlAnsicht: View {
    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var nova: Nova
    @State private var wahl = Privatwahl.aktuell
    @State private var dialog: ErlaubnisArt?
    @State private var auswahl: [String] = []
    @State private var art: ErlaubnisArt = .kalender
    @State private var bestaetigen = false
    @State private var hinweis = ""

    var body: some View {
        Form {
            Section {
                zeile(.kalender, "Kalender", wahl.kalender.count)
                zeile(.erinnerungen, "Erinnerungslisten", wahl.listen.count)
                if !hinweis.isEmpty { Text(hinweis).font(.footnote) }
            } header: {
                Text("Nur für dich")
            } footer: {
                Text("Wähle nur eigene, ungeteilte iCloud-Kalender und Listen. Apple meldet Freigaben nicht zuverlässig. Vor dem Teilen hier abwählen. Nach 14 Tagen bitte neu bestätigen.")
            }
            Section {
                Toggle("Mit Nova zu Hause teilen", isOn: Binding(get: { wahl.anServer }, set: {
                    wahl.anServer = $0
                    wahl.speichern()
                })).disabled(!wahl.aktiv && !wahl.anServer)
                if wahl.anServer {
                    Button("Jetzt abgleichen") { Task { await nova.tagesblickSenden(manuell: true) } }
                }
                if !nova.abgleich.isEmpty { Text(nova.abgleich).font(.footnote) }
            } footer: {
                Text("Beim Öffnen und bei Änderungen in der offenen App erhält der Nova-Server bis zu sechs Termine und sechs Erinnerungen. Nur Titel und Zeit. Bei Kalenderfragen im Chat erhält auch die gewählte KI die passenden Daten. Ausschalten sendet einen leeren Überblick. Ohne Verbindung folgt das beim nächsten Öffnen.")
            }
        }
        .navigationTitle("Meine iCloud-Auswahl")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $dialog) { typ in
            KalenderDialog(art: typ == .kalender ? .event : .reminder, bisher: wahl) { aus in
                dialog = nil
                guard let aus else { return }
                guard aus.allSatisfy({ Privatwahl.zulaessig($0, art: typ == .kalender ? .event : .reminder) }) else {
                    hinweis = "Bitte nur deine eigenen beschreibbaren iCloud-Kalender oder Listen wählen."
                    return
                }
                art = typ
                auswahl = aus.map(\.calendarIdentifier).sorted()
                if auswahl.isEmpty { uebernehmen() } else { bestaetigen = true }
            }
        }
        .alert("Gehört die Auswahl nur dir?", isPresented: $bestaetigen) {
            Button("Ja, nichts ist geteilt") { uebernehmen() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Prüfe in iCloud, dass keine der ausgewählten Listen und Kalender mit anderen geteilt ist.")
        }
    }

    private func uebernehmen() {
        let bis = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
        if art == .kalender {
            wahl.kalender = auswahl
            wahl.kalenderBis = bis
        } else {
            wahl.listen = auswahl
            wahl.listenBis = bis
        }
        if !wahl.aktiv { wahl.anServer = false }
        wahl.speichern()
        hinweis = "Auswahl gespeichert."
    }

    private func zeile(_ typ: ErlaubnisArt, _ name: String, _ anzahl: Int) -> some View {
        Button {
            Task {
                if !erlaubnisse.stand(typ).lesbar { await erlaubnisse.fragen(typ) }
                erlaubnisse.auffrischen()
                guard erlaubnisse.stand(typ).lesbar else {
                    hinweis = "Erlaube Nova in den iPhone-Einstellungen den vollständigen Lesezugriff."
                    return
                }
                dialog = typ
            }
        } label: {
            LabeledContent(name, value: anzahl == 0 ? "Auswählen" : "\(anzahl) gewählt")
        }
    }
}