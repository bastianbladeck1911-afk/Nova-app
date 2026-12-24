// Meine Projekte (Auftrag 028): die Liste, die Zero auf dem Mini-PC pflegt. Die App zeigt nur an.
import SwiftUI

struct ProjekteAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier siehst du, woran Nova für dich baut. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if let projekte = nova.projekte {
                    TimelineView(.everyMinute) { zeit in
                        if let stand = nova.gesamtstand {
                            if !stand.frisch(am: zeit.date) {
                                Text("Stand veraltet oder Zeit unklar. Zuletzt " + stand.aktualisiert)
                            } else if nova.stand != .verbunden {
                                Text("Keine aktuelle Verbindung. Bitte erneut prüfen.")
                            } else {
                                standKacheln(stand, am: zeit.date)
                            }
                        } else {
                            Text("Der aktuelle Stand fehlt. Bitte erneut laden.")
                        }
                    }
                    ForEach(projekte) { projekt in
                        karte(projekt)
                    }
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
        .navigationTitle("Stand")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task {
            await nova.projekteLaden()
        }
        .refreshable {
            await nova.projekteLaden()
        }
    }

    /// Die Kacheln der Seite „Stand“: wartet auf dich, läuft, Haus, Stand der Daten. Nur Anzeige.
    private func standKacheln(_ stand: StandGesamt, am jetzt: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !nova.fragen.isEmpty {
                kachel("Wartet auf deine Antwort", symbol: "questionmark.circle",
                       zeilen: nova.fragen.map { $0.text }, zahl: nova.fragen.count)
            }
            if let fragen = stand.fragen, fragen.anzahl > 0 {
                kachel("Nova hat Fragen an dich", symbol: "text.bubble", zeilen: fragen.liste, zahl: fragen.anzahl)
            }
            if let auftraege = stand.auftraege, auftraege.anzahl > 0 {
                kachel("Aufträge, an denen Nova arbeitet", symbol: "paperplane",
                       zeilen: auftraege.liste.map { $0.zeit + ": " + $0.text }, zahl: auftraege.anzahl)
            }
            if !stand.vollstaendig {
                Text("Angaben fehlen. Offene Vorgänge sind nur teilweise bekannt.")
            } else if !nova.weggelegt.isEmpty || !nova.auftragsliste.offen.isEmpty ||
                        (stand.karten?.anzahl ?? 0) > nova.fragen.count {
                Text("Weitere Karten warten im Gespräch auf dich.")
            } else if nova.nachrichtUnbestaetigt {
                Text("Eine Nachricht ist noch nicht bestätigt. Bitte im Gespräch nachsehen.")
            } else if nova.kartenstandFehlt {
                Text("Offene Karten noch nicht vollständig geprüft. Bitte im Gespräch aktualisieren.")
            } else if nova.keineOffenenVorgaenge(stand, am: jetzt) {
                Text("Keine offenen Fragen oder Aufträge gemeldet.")
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte)
            }
            if let wartet = stand.wartet, wartet > 0 {
                kachel("Erledigt, wartet auf den richtigen Zeitpunkt", symbol: "hourglass", zeilen: [], zahl: wartet)
            }
            if let gesundheit = stand.gesundheit, !gesundheit.zeit.isEmpty {
                if stand.ohneBefund(am: jetzt) {
                    Text("Letzte Serverprüfung ohne Befund · " + gesundheit.zeit)
                } else if gesundheit.stufe == "hinweis" || !gesundheit.auffaellig.isEmpty {
                    kachel("Nova-Server prüfen", symbol: "heart.text.square",
                           zeilen: gesundheit.auffaellig.isEmpty ? ["Genaueres ist nicht bekannt."] : gesundheit.auffaellig, zahl: nil)
                } else {
                    Text("Serverprüfung zu alt oder unklar. Zuletzt " + gesundheit.zeit)
                }
            }
            Text("Stand von " + stand.aktualisiert)
                .font(.footnote)
                .foregroundStyle(farbe.tinte2)
        }
    }

    private func kachel(_ titel: String, symbol: String, zeilen: [String], zahl: Int?) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .foregroundStyle(farbe.tinte2)
                    .accessibilityHidden(true)
                Text(verbatim: titel)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(farbe.tinte)
                if let zahl {
                    Spacer()
                    Text(verbatim: String(zahl))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(farbe.tinte2)
                }
            }
            if !zeilen.isEmpty {
                Text(verbatim: zeilen.joined(separator: "\n"))
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: form, bedienbar: false))
        .accessibilityElement(children: .combine)
    }

    private func karte(_ projekt: Projekt) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: projekt.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(farbe.tinte)
            Text(verbatim: projekt.stand)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(farbe.tinte2)
            Text(verbatim: projekt.kurz)
                .font(.subheadline)
                .foregroundStyle(farbe.tinte)
            if !projekt.weiter.isEmpty {
                Text(verbatim: "Als Nächstes: " + projekt.weiter)
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: form, bedienbar: false))
    }
}
