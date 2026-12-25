// Trading-Lab: Serverrunde anzeigen und lokal mit abgeschlossenen Spielgeldständen rechnen.
// Kein echtes Geld, keine Zugänge, kein Schreibweg, keine Rangfolge, keine Farbwertung, keine Prognose.
import SwiftUI

struct LaborAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @State private var lernrunde = false
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier siehst du die Spielgeldrunde. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if let labor = nova.gesamtstand?.labor {
                    Picker("Ansicht", selection: $lernrunde) {
                        Text("Serverbots").tag(false)
                        Text("Lernrunde").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if lernrunde {
                        Lernrunde(labor: labor, farbe: farbe)
                    } else if let tag = LaborRechnung.versuchstag(von: labor.von, bis: labor.bis, punkte: labor.punkte) {
                        ergebnis(labor, tag: tag)
                    } else {
                        Text("Frühere Runde · Archiv").font(KP.titel(23).bold())
                        Text(verbatim: LaborRechnung.hinweis).font(KP.dm(13))
                        Text(verbatim: labor.von + " bis " + labor.bis).font(KP.dm(15))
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
            Text("Tag \(tag) · Spielgeld").font(KP.titel(23).weight(.bold))
            Text("Start am 17.12.2026 mit je 200 €").font(KP.dm(15))
            Label(LaborRechnung.laufstatus(labor, bestaetigt: bestaetigt, jetzt: jetzt),
                  systemImage: pruefung != nil ? "checkmark.circle" : "clock.badge.questionmark")
                .font(KP.dm(15,fett: true))
            Text("Letzter Tagesstand vom " + labor.bis + " (UTC)").font(KP.dm(13))
            if let p = pruefung {
                Text("Entscheidung vom " + LaborRechnung.laufzeit(p.beschlossen)).font(KP.dm(13))
                Text("Letzte abgeschlossene Kursdaten: " + p.kursdatum + " (UTC)").font(KP.dm(13))
                Text("Geplant für den Tagesbeginn " + p.fuer + " (UTC)").font(KP.dm(13))
                if let naechste = LaborRechnung.naechstePruefung(p, jetzt: jetzt) {
                    Text("Nächste geplante Prüfung: " + naechste).font(KP.dm(13))
                }
            }
        }
        .foregroundStyle(farbe.tinte)
        if let hinweis = LaborRechnung.zeitreihe(tag: tag, anzahl: labor.punkte.count) {
            Label(hinweis, systemImage: "calendar").font(KP.dm(13)).foregroundStyle(farbe.tinte2)
        }
        Text(tag == 1
             ? "Am ersten Tag haben die Bots für morgen entschieden. Es gibt noch keinen Gewinn oder Verlust."
             : "Die Bots entscheiden vor dem nächsten Tagesbeginn. Die Rechnung enthält Gebühren und einen Preisnachteil.")
            .font(KP.dm(15)).foregroundStyle(farbe.tinte2)
        ForEach(labor.ansaetze.filter { LaborRechnung.gelernt($0.name) != nil }) { bot in
            VStack(alignment: .leading, spacing: 8) {
                Text(bot.name).font(KP.dm(17,fett: true))
                Text(LaborRechnung.euro(bot.ende)).font(KP.titel(28).bold()).monospacedDigit()
                Text(LaborRechnung.unterschied(bot.ende)).font(KP.dm(15))
                if tag > 1 { kurve(Array(bot.kurve.dropFirst())) }
                if let p = pruefung, let satz = LaborRechnung.entscheidung(p, bot: bot.name) {
                    Text(satz).font(KP.dm(17).weight(.medium)).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Aktuelle Entscheidung nicht bestätigt.").font(KP.dm(17)).fixedSize(horizontal: false, vertical: true)
                }
                if let satz = LaborRechnung.gelernt(bot.name) {
                    Text(satz).font(KP.dm(13)).foregroundStyle(farbe.tinte2).fixedSize(horizontal: false, vertical: true)
                }
                Text("Größter Rückgang vom Hoch " + LaborRechnung.prozent(bot.rueckgang))
                    .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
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
                .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
        }
        .padding(.vertical, 8)
        DisclosureGroup("Letzte Käufe und Verkäufe") {
            tradesKarte(labor.trades)
        }
        .padding(.vertical, 8)
        Text("Nur ein Versuch mit Spielgeld. Ob die Regeln auf neuen Kursen bestehen, zeigt sich frühestens nach 90 neuen Tagen.")
            .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
    }

    private func ansatzKarte(_ ansatz: StandGesamt.Labor.Ansatz) -> some View {
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: ansatz.name)
                .font(KP.dm(17,fett: true))
                .foregroundStyle(farbe.tinte)
            Text(verbatim: "Spielgeld-Kontostand: " + LaborRechnung.euro(ansatz.ende) + " (Start 200,00 €)")
                .font(KP.dm(15))
                .foregroundStyle(farbe.tinte)
            Text(verbatim: "Rendite " + LaborRechnung.prozent(ansatz.rendite) + ", größter Rückgang " + LaborRechnung.prozent(ansatz.rueckgang))
                .font(KP.dm(15))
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
                .font(KP.dm(17,fett: true))
                .foregroundStyle(farbe.tinte)
            if trades.isEmpty {
                Text(verbatim: "Noch keine Käufe oder Verkäufe.")
                    .font(KP.dm(15))
                    .foregroundStyle(farbe.tinte2)
            } else {
                Text(verbatim: trades.reversed().map { $0.datum + ": " + $0.ansatz + ", " + $0.art + " " + $0.waehrung + " für " + LaborRechnung.euro($0.betrag) }
                    .joined(separator: "\n"))
                    .font(KP.dm(15))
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

private struct Lernrunde: View {
    let labor: StandGesamt.Labor
    let farbe: Tiefblau
    @State private var profil = Lernlabor.Profil.mutig

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spielgeld auf diesem Gerät").font(KP.titel(23).bold())
            Text("Beide Konten starten mit 200 €. Deine Serverbots bleiben unverändert.")
                .foregroundStyle(farbe.tinte2)
            if let daten = Lernlabor.messungen(labor, jetzt: Date()), daten.count >= 4 {
                let schritte = Lernlabor.simulieren(daten, profil: profil)
                if let ende = schritte.last {
                    Picker("Maximaler Einsatz", selection: $profil) {
                        ForEach(Lernlabor.Profil.allCases, id: \.self) { p in
                            Text("Bis \(p.rawValue) %").tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Von \(daten[2].datum) bis \(ende.id) · UTC")
                        .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
                    vergleich(schritte, ende: ende)
                    protokoll(schritte)
                    regeln
                } else {
                    Text("Die Kontostände sind unplausibel. Zieh nach unten, um sie neu zu laden.")
                }
            } else {
                Text("Für die Lernrunde braucht Nova mindestens vier abgeschlossene, zeitlich geordnete Stände von „Halten“ aus der aktuellen Runde.")
            }
        }
        .font(KP.dm(15))
        .foregroundStyle(farbe.tinte)
    }

    private func vergleich(_ schritte: [Lernlabor.Schritt], ende: Lernlabor.Schritt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lernbot").font(KP.dm(17, fett: true))
            Text(LaborRechnung.euro(ende.lernbot.stand)).font(KP.titel(30).bold())
            if ende.lernbot.gestoppt {
                Label("Verlustbremse aktiv · Rest in bar", systemImage: "pause.circle")
            }
            kurven(schritte)
            bilanz(ende.lernbot)
            Divider()
            LabeledContent("Feste Quote · gestrichelt", value: LaborRechnung.euro(ende.vergleich.stand))
                .font(KP.dm(15, fett: true))
            bilanz(ende.vergleich)
            if ende.vergleich.gestoppt {
                Label("Verlustbremse aktiv · Rest in bar", systemImage: "pause.circle")
            }
        }
        .monospacedDigit()
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glas()
    }

    private func bilanz(_ konto: Lernlabor.Konto) -> some View {
        Text("Kosten \(LaborRechnung.euro(konto.kosten)) · Größter Rückgang \(LaborRechnung.prozent(konto.rueckgang * 100))")
            .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
    }

    // Beide Linien gemeinsam skalieren, damit gleiche Stände auf gleicher Höhe liegen.
    private func kurven(_ schritte: [Lernlabor.Schritt]) -> some View {
        let lerner = [200.0] + schritte.map { $0.lernbot.stand }
        let fest = [200.0] + schritte.map { $0.vergleich.stand }
        let hoehen = LaborRechnung.balken(lerner + fest).map(\.hoehe)
        return ZStack {
            KurvenLinie(hoehen: Array(hoehen.prefix(lerner.count)))
                .stroke(farbe.akzent, lineWidth: 2.5)
            KurvenLinie(hoehen: Array(hoehen.suffix(fest.count)))
                .stroke(farbe.tinte, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
        .frame(height: 76)
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }

    private func protokoll(_ schritte: [Lernlabor.Schritt]) -> some View {
        DisclosureGroup("Lernverlauf · \(schritte.count) Schritte") {
            ForEach(schritte.reversed()) { schritt in
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent(schritt.id, value: LaborRechnung.euro(schritt.lernbot.stand))
                    Text("\(schritt.regel.rawValue) · Einsatz \(Int((schritt.anteil * 100).rounded())) %")
                        .foregroundStyle(farbe.tinte2)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var regeln: some View {
        DisclosureGroup("Wie lernt der Bot?") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Die Messreihe stammt aus dem Spielgeldkonto „Halten“. Die Abstände können variieren. Der heutige UTC-Tag bleibt außen vor.")
                Text("Trend setzt nach Anstiegen ein, Gegenbewegung nach Rückgängen. Der Bot beginnt mit Trend. Nach jedem Schritt zählen dessen Nettorenditen je Regel zu 20 % und die bisherige Bewertung zu 80 %.")
                Text("Die höhere Bewertung bestimmt die Regel. Sind beide negativ, pausiert der Bot. Ein Signal gilt erst am nächsten Messpunkt.")
                Text("Das Vergleichskonto setzt bei jedem Schritt den gewählten Höchstanteil ein. Beide Konten zahlen zusätzlich 0,2 % pro umgeschichtetem Betrag. Die Endstände enthalten offene Positionen.")
                Text("Ab 15 % Rückgang vom Hoch verkauft das betroffene Konto am Messpunkt und bleibt in bar. Der Verlust kann höher ausfallen.")
            }
            .padding(.vertical, 8)
            .foregroundStyle(farbe.tinte2)
        }
    }
}
