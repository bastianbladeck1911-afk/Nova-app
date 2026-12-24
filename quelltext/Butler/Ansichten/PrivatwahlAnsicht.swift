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
                if !hinweis.isEmpty { Text(hinweis).font(KP.dm(13)) }
            } header: {
                Text("Nur für dich")
            } footer: {
                Text("Wähle nur eigene, ungeteilte iCloud-Kalender und Listen. Die Auswahl gilt 14 Tage für dieses iPhone. Vor dem Teilen hier abwählen.")
            }
            Section {
                Text("Übertragung aus. Ob ein Kalender oder eine Liste geteilt ist, kann Nova nicht sicher feststellen. Die Daten bleiben auf dem iPhone, auch bei Chat und Vorlesen.")
                Button("Frühere Serverübersicht leeren") {
                    Task { await nova.tagesblickSenden(manuell: true) }
                }
                if wahl.aktiv {
                    Button("Auswahl widerrufen") {
                        wahl = Privatwahl()
                        wahl.speichern()
                        hinweis = "Lokale Auswahl aufgehoben."
                    }
                }
                if !nova.abgleich.isEmpty { Text(nova.abgleich).font(KP.dm(13)) }
            } footer: {
                Text("Nova bestätigt die Leerung erst nach Rückmeldung des Nova-Servers.")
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
        wahl.speichern()
        hinweis = "Auswahl gespeichert."
    }

    private func zeile(_ typ: ErlaubnisArt, _ name: String, _ anzahl: Int) -> some View {
        Button {
            Task {
                if !erlaubnisse.stand(typ).lesbar { await erlaubnisse.fragen(typ) }
                erlaubnisse.auffrischen()
                guard erlaubnisse.stand(typ).lesbar else {
                    hinweis = "Zum Lesen verlangt iOS vollen Zugriff. Nova liest nur deine Auswahl."
                    return
                }
                dialog = typ
            }
        } label: {
            LabeledContent(name, value: anzahl == 0 ? "Auswählen" : "\(anzahl) gewählt")
        }
    }
}