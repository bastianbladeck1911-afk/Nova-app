// Hintergrundaufgaben (Auftrag 045), Stufe 1: nur Anzeige. Welche Prüfungen im Hintergrund laufen, wann zuletzt, mit welchem Ergebnis.
// Lokale Aufgaben und ausdrücklich bestätigte Änderungen auf dem freigeschalteten Server.
import SwiftUI

struct HintergrundAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if nova.basis != nil {
                    Betriebsanzeige()
                    AblaufAuswahl()
                    Divider()
                    Text("Auf dem Nova-Server").font(.headline)
                    Text(nova.basis?.zeitwahl == nil
                         ? "Schalter für den Server brauchen noch die neue Serverversion."
                         : "Eine Änderung braucht Face ID. Geschützte Dienste laufen weiter. Der angezeigte Zustand kann einige Minuten nachlaufen.").font(.footnote)
                    if !nova.basisMeldung.isEmpty { Text(nova.basisMeldung).font(.footnote) }
                }
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier siehst du, was Nova im Hintergrund prüft. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if let stand = nova.gesamtstand, let hintergrund = stand.hintergrund, !hintergrund.liste.isEmpty {
                    TimelineView(.everyMinute) { zeit in
                        if stand.frisch(am: zeit.date) && nova.stand == .verbunden {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(verbatim: HintergrundRechnung.zusammenfassung(hintergrund.liste))
                                    .font(.subheadline.weight(.semibold))
                                ForEach(hintergrund.liste) { eintrag in
                                    karte(eintrag)
                                    ServerAblauf(eintrag: eintrag)
                                }
                            }
                        } else {
                            Text("Der Stand der Hintergrundaufgaben ist nicht aktuell. Bitte neu laden.")
                        }
                    }
                } else if nova.gesamtstand != nil || nova.projekte != nil {
                    Text(verbatim: "Zurzeit gibt es keine Angaben zu den Hintergrundaufgaben. Deshalb zeigt Nova hier nichts.")
                        .foregroundStyle(farbe.tinte2)
                } else if let meldung = nova.meldung {
                    Text(verbatim: meldung)
                        .foregroundStyle(farbe.tinte2)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .padding(.horizontal, Mass.rand)
            .padding(.vertical, Mass.abstand)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(TiefblauGrund())
        .navigationTitle("Hintergrundaufgaben")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task {
            await nova.projekteLaden()
        }
        .refreshable {
            await nova.projekteLaden()
        }
    }

    private func ergebnisFarbe(_ wert: String) -> Color {
        switch wert {
        case "gruen": return .green
        case "gelb": return .orange
        case "rot": return .red
        default: return farbe.tinte2
        }
    }

    private func karte(_ eintrag: StandGesamt.Hintergrund.Eintrag) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: HintergrundRechnung.symbol(eintrag.ergebnis))
                .foregroundStyle(ergebnisFarbe(eintrag.ergebnis))
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: eintrag.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(farbe.tinte)
                Text(verbatim: HintergrundRechnung.ergebnis(eintrag.ergebnis) + " · " + HintergrundRechnung.letzterLauf(eintrag))
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte)
                Text(verbatim: "Läuft: " + eintrag.takt)
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
                Text(verbatim: HintergrundRechnung.kontingent(eintrag.ki))
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: form, bedienbar: false))
        .accessibilityElement(children: .combine)
    }
}
