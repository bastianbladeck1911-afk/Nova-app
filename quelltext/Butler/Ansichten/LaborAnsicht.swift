// Trading-Lab (Auftrag 041): Spielgeld-Rückblick auf öffentliche Tageskurse. Nur Anzeige: Kurve (als Linie), Kontostand je Ansatz, letzte Trades.
// Kein echtes Geld, keine Zugänge, kein Schreibweg, keine Rangfolge, keine Farbwertung, keine Prognose.
import SwiftUI

struct LaborAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier siehst du den Spielgeld-Rückblick. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if let labor = nova.gesamtstand?.labor {
                    Text(verbatim: LaborRechnung.hinweis)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(farbe.tinte)
                    Text(verbatim: "Zeitraum " + labor.von + " bis " + labor.bis + ". Berechnet am " + labor.berechnet + ".")
                        .font(.footnote)
                        .foregroundStyle(farbe.tinte2)
                    ForEach(LaborRechnung.reihenfolge(labor.ansaetze)) { ansatz in
                        ansatzKarte(ansatz)
                    }
                    tradesKarte(labor.trades)
                } else if nova.gesamtstand != nil || nova.projekte != nil {
                    Text(verbatim: "Zurzeit gibt es keine aktuelle Berechnung. Deshalb zeigt Nova hier nichts.")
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
        .navigationTitle("Trading-Lab")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task {
            await nova.projekteLaden()
        }
        .refreshable {
            await nova.projekteLaden()
        }
    }

    private func ansatzKarte(_ ansatz: StandGesamt.Labor.Ansatz) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: ansatz.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(farbe.tinte)
            Text(verbatim: "Spielgeld-Kontostand: " + LaborRechnung.euro(ansatz.ende) + " (Start 200,00 €)")
                .font(.subheadline)
                .foregroundStyle(farbe.tinte)
            Text(verbatim: "Rendite " + LaborRechnung.prozent(ansatz.rendite) + ", größter Rückgang " + LaborRechnung.prozent(ansatz.rueckgang))
                .font(.subheadline)
                .foregroundStyle(farbe.tinte)
            kurve(ansatz.kurve)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: form, bedienbar: false))
        .accessibilityElement(children: .combine)
    }

    /// Die Kurve als Linie, in einer Farbe, jede Kurve auf ihre eigene Höhe bezogen.
    private func kurve(_ werte: [Double]) -> some View {
        KurvenLinie(hoehen: LaborRechnung.balken(werte).map { $0.hoehe })
            .stroke(farbe.tinte2, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(height: 48)
            .padding(.vertical, 2)
            .accessibilityHidden(true)
    }

    private func tradesKarte(_ trades: [StandGesamt.Labor.Handel]) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Letzte Spielgeld-Trades")
                .font(.body.weight(.semibold))
                .foregroundStyle(farbe.tinte)
            if trades.isEmpty {
                Text(verbatim: "Keine Trades vorhanden.")
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte2)
            } else {
                Text(verbatim: trades.reversed().map { $0.datum + ": " + $0.ansatz + ", " + $0.art + " " + $0.waehrung + " für " + LaborRechnung.euro($0.betrag) }
                    .joined(separator: "\n"))
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: form, bedienbar: false))
    }
}

/// Eine einfache Linie durch die Stützpunkte (0 = unten, 1 = oben). Zeichnet nur, rechnet nichts.
struct KurvenLinie: Shape {
    let hoehen: [Double]

    func path(in rect: CGRect) -> Path {
        var weg = Path()
        guard !hoehen.isEmpty else { return weg }
        let schritt = hoehen.count > 1 ? rect.width / CGFloat(hoehen.count - 1) : 0
        for (nr, h) in hoehen.enumerated() {
            let punkt = CGPoint(x: rect.minX + schritt * CGFloat(nr), y: rect.maxY - rect.height * CGFloat(min(max(h, 0), 1)))
            if nr == 0 { weg.move(to: punkt) } else { weg.addLine(to: punkt) }
        }
        if hoehen.count == 1 { weg.addLine(to: CGPoint(x: rect.maxX, y: weg.currentPoint?.y ?? rect.midY)) }
        return weg
    }
}
