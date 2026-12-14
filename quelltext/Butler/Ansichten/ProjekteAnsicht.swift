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
        .navigationTitle("Meine Projekte")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task {
            await nova.projekteLaden()
        }
        .refreshable {
            await nova.projekteLaden()
        }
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
