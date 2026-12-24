// Trading-Lab (Auftrag 041): Spielgeldrunde mit öffentlichen Tageskursen. Nur Anzeige: Kurve (als Linie), Kontostand je Ansatz, letzte Trades.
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
                    VerbindenHinweis(satz: "Hier siehst du die Spielgeldrunde. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if let labor = nova.gesamtstand?.labor {
                    if let tag = LaborRechnung.versuchstag(von: labor.von, bis: labor.bis, punkte: labor.punkte) {
                        ergebnis(labor, tag: tag)
                    } else {
                        Text("Frühere Runde · Archiv").font(.title2.bold())
                        Text(verbatim: LaborRechnung.hinweis).font(.footnote)
                        Text(verbatim: labor.von + " bis " + labor.bis).font(.subheadline)
                        ForEach(LaborRechnung.reihenfolge(labor.ansaetze)) { ansatz in
                            ansatzKarte(ansatz)
                        }
                        tradesKarte(labor.trades)
                    }
                } else if nova.gesamtstand != nil || nova.projekte != nil {
                    Text(verbatim: "Der aktuelle Stand der Bots fehlt. Zieh die Seite nach unten, um ihn erneut abzurufen.")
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

    @ViewBuilder private func ergebnis(_ labor: StandGesamt.Labor, tag: Int) -> some View {
        let jetzt = Date()
        let bestaetigt = nova.gesamtstand?.frisch(am: jetzt) == true && nova.stand == .verbunden && nova.meldung == nil
        let pruefung = LaborRechnung.aktuellePruefung(labor, bestaetigt: bestaetigt, jetzt: jetzt)
        VStack(alignment: .leading, spacing: 6) {
            Text("Tag \(tag) · Spielgeld").font(.title2.weight(.bold))
            Text("Start am 17.12.2026 mit je 200 €").font(.subheadline)
            Label(LaborRechnung.laufstatus(labor, bestaetigt: bestaetigt, jetzt: jetzt),
                  systemImage: pruefung != nil ? "checkmark.circle" : "clock.badge.questionmark")
                .font(.subheadline.weight(.semibold))
            Text("Letzter Tagesstand vom " + labor.bis + " (UTC)").font(.footnote)
            if let p = pruefung {
                Text("Entscheidung vom " + LaborRechnung.laufzeit(p.beschlossen)).font(.footnote)
                Text("Letzte abgeschlossene Kursdaten: " + p.kursdatum + " (UTC)").font(.footnote)
                Text("Geplant für den Tagesbeginn " + p.fuer + " (UTC)").font(.footnote)
                if let naechste = LaborRechnung.naechstePruefung(p, jetzt: jetzt) {
                    Text("Nächste geplante Prüfung: " + naechste).font(.footnote)
                }
            }
        }
        .foregroundStyle(farbe.tinte)
        if let hinweis = LaborRechnung.zeitreihe(tag: tag, anzahl: labor.punkte.count) {
            Label(hinweis, systemImage: "calendar").font(.footnote).foregroundStyle(farbe.tinte2)
        }
        Text(tag == 1
             ? "Am ersten Tag haben die Bots für morgen entschieden. Es gibt noch keinen Gewinn oder Verlust."
             : "Die Bots entscheiden vor dem nächsten Tagesbeginn. Die Rechnung enthält Gebühren und einen Preisnachteil.")
            .font(.subheadline).foregroundStyle(farbe.tinte2)
        ForEach(labor.ansaetze.filter { LaborRechnung.gelernt($0.name) != nil }) { bot in
            VStack(alignment: .leading, spacing: 8) {
                Text(bot.name).font(.headline)
                Text(LaborRechnung.euro(bot.ende)).font(.title.bold()).monospacedDigit()
                Text(LaborRechnung.unterschied(bot.ende)).font(.subheadline)
                if tag > 1 { kurve(Array(bot.kurve.dropFirst())) }
                if let p = pruefung, let satz = LaborRechnung.entscheidung(p, bot: bot.name) {
                    Text(satz).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Aktuelle Entscheidung nicht bestätigt.").font(.body).fixedSize(horizontal: false, vertical: true)
                }
                if let satz = LaborRechnung.gelernt(bot.name) {
                    Text(satz).font(.footnote).foregroundStyle(farbe.tinte2).fixedSize(horizontal: false, vertical: true)
                }
                Text("Größter Rückgang vom Hoch " + LaborRechnung.prozent(bot.rueckgang))
                    .font(.footnote).foregroundStyle(farbe.tinte2)
            }
            .foregroundStyle(farbe.tinte)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glas().accessibilityElement(children: .combine)
        }
        DisclosureGroup("Mit Halten und Nichtstun vergleichen") {
            ForEach(labor.ansaetze.filter { LaborRechnung.gelernt($0.name) == nil }) { a in
                LabeledContent(a.name, value: LaborRechnung.euro(a.ende)).padding(.vertical, 6)
            }
            Text("Halten legt das ganze Spielgeld an. Nichtstun behält 200 €. Die Bots behalten je 100 € Reserve.")
                .font(.footnote).foregroundStyle(farbe.tinte2)
        }
        .padding(.vertical, 8)
        DisclosureGroup("Letzte Käufe und Verkäufe") {
            tradesKarte(labor.trades)
        }
        .padding(.vertical, 8)
        Text("Nur ein Versuch mit Spielgeld. Ob die Regeln auf neuen Kursen bestehen, zeigt sich frühestens nach 90 neuen Tagen.")
            .font(.footnote).foregroundStyle(farbe.tinte2)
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
            Text(verbatim: "Spielgeld")
                .font(.body.weight(.semibold))
                .foregroundStyle(farbe.tinte)
            if trades.isEmpty {
                Text(verbatim: "Noch keine Käufe oder Verkäufe.")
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
