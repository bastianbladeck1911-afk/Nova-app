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
                    if let stand = nova.gesamtstand {
                        standKacheln(stand)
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
    private func standKacheln(_ stand: StandGesamt) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let karten = stand.karten, karten.anzahl > 0 {
                kachel("Wartet auf deine Antwort", symbol: "questionmark.circle",
                       zeilen: karten.liste.map { $0.text }, zahl: karten.anzahl)
            }
            if let fragen = stand.fragen, fragen.anzahl > 0 {
                kachel("Nova hat Fragen an dich", symbol: "text.bubble", zeilen: fragen.liste, zahl: fragen.anzahl)
            }
            if let auftraege = stand.auftraege, auftraege.anzahl > 0 {
                kachel("Aufträge, an denen Nova arbeitet", symbol: "paperplane",
                       zeilen: auftraege.liste.map { $0.zeit + ": " + $0.text }, zahl: auftraege.anzahl)
            }
            if leer(stand) {
                Text(verbatim: "Im Moment ist nichts offen. Alles in Ordnung.")
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte)
            }
            if let wartet = stand.wartet, wartet > 0 {
                kachel("Erledigt, wartet auf den richtigen Zeitpunkt", symbol: "hourglass", zeilen: [], zahl: wartet)
            }
            if let gesundheit = stand.gesundheit {
                kachel(gesundheit.stufe == "gut" ? "Mini-PC: alles gut" : (gesundheit.stufe == "warnung" ? "Mini-PC: Bitte nachsehen" : "Mini-PC: Etwas ist auffällig"),
                       symbol: "heart.text.square",
                       zeilen: gesundheit.stufe == "gut" ? [] : (gesundheit.auffaellig.isEmpty ? ["Genaueres ist nicht bekannt."] : gesundheit.auffaellig), zahl: nil)
            }
            Text(verbatim: (stand.veraltet ? "Achtung: Diese Angaben sind nicht mehr frisch (zuletzt " + stand.aktualisiert + ")" : "Stand von " + stand.aktualisiert))
                .font(.footnote)
                .foregroundStyle(farbe.tinte2)
        }
    }

    private func leer(_ stand: StandGesamt) -> Bool {
        (stand.karten?.anzahl ?? 0) == 0 && (stand.fragen?.anzahl ?? 0) == 0 && (stand.auftraege?.anzahl ?? 0) == 0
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
