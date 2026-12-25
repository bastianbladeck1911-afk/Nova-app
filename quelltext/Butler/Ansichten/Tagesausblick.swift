import SwiftUI
import EventKit
import Combine

/// Zeigt nur den nächsten Termin und die nächste fällige Erinnerung der privaten Auswahl.
struct Tagesausblick: View {
    let sichtbar: Bool
    @EnvironmentObject private var nova: Nova
    @AppStorage(AppAblauf.morgen.schluessel) private var aktiv = true
    @State private var naechster: Termin?
    @State private var faellig: Aufgabe?
    @State private var auswahl: Privatwahl?
    @State private var wechsel = 0

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let jetzt = zeit.date
            let darfLesen = sichtbar && aktiv && nova.basis != nil && Tageszugang.ueberblick(jetzt)
            VStack(alignment: .leading, spacing: 0) {
                if darfLesen && auswahl == Privatwahl.aktuell {
                    if let t = naechster {
                        let wann = t.ganztags ? "Ganztägig" : t.beginn <= jetzt ? "Jetzt" : Tageshilfe.zeit(t.beginn)
                        zeile("calendar", wann, t.titel)
                    }
                    if let a = faellig, let datum = a.faellig {
                        let wann = datum == Calendar.current.startOfDay(for: jetzt) ? "Heute" :
                            datum < jetzt ? "Noch offen" : Tageshilfe.zeit(datum)
                        zeile("bell", wann, a.titel)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: darfLesen ? Int(jetzt.timeIntervalSince1970 / 60) + wechsel * 10000000 : -1) {
                guard darfLesen else { zuruecksetzen(); return }
                await laden(jetzt)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            zuruecksetzen()
            wechsel += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            zuruecksetzen()
            wechsel += 1
        }
    }

    private func zuruecksetzen() {
        naechster = nil
        faellig = nil
        auswahl = nil
    }

    private func zeile(_ symbol: String, _ wann: String, _ titel: String) -> some View {
        NavigationLink(value: Bereich.dashboard) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                Text(wann).font(KP.dm(15, fett: true))
                Text(verbatim: titel).font(KP.dm(15)).lineLimit(1)
                Image(systemName: "chevron.right").font(.caption)
            }.padding(.horizontal, 12).frame(minHeight: 44)
                .background(KP.creme.opacity(0.82), in: Capsule())
        }
    }

    private func laden(_ jetzt: Date) async {
        let w = Privatwahl.aktuell
        var termin: Termin?
        if !w.kalender.isEmpty, let termine = await Task.detached(operation: { Leser.termine(ab: jetzt) }).value {
            termin = Tageshilfe.naechsterTermin(termine, jetzt: jetzt)
        }
        var erinnerung: Aufgabe?
        if !Task.isCancelled, !w.listen.isEmpty, let liste = await Leser.aufgaben(),
           let ende = Calendar.current.dateInterval(of: .day, for: jetzt)?.end {
            let offen = liste.filter { ($0.faellig ?? .distantFuture) < ende }.sorted {
                ($0.faellig ?? .distantFuture) < ($1.faellig ?? .distantFuture)
            }
            erinnerung = offen.first { ($0.faellig ?? .distantPast) >= jetzt } ?? offen.last
        }
        guard !Task.isCancelled, sichtbar, aktiv, nova.basis != nil, w == Privatwahl.aktuell else { return }
        naechster = termin
        faellig = erinnerung
        auswahl = w
    }
}
