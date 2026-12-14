// Die Chatzeile am unteren Rand (Auftrag 023; seit Auftrag 025 geht der Text an Nova auf dem Mini-PC). Rechts ein runder Knopf, der sich wandelt:
// Mikrofon, solange die Zeile leer und die Tastatur zu ist; Senden, sobald getippt wird; Stopp, solange Nova zuhört.
// Die Zeile rutscht mit der Tastatur nach oben (das macht das iPhone selbst).
// Um Mikrofon und Spracherkennung wird erst beim ersten Tipp auf das Mikrofon gefragt.
import SwiftUI

struct Chatzeile: View {
    var tippt: FocusState<Bool>.Binding
    /// Ist die App mit Nova verbunden? Sonst bleibt der Senden-Knopf gesperrt, und der Text bleibt stehen.
    let bereit: Bool
    /// Schickt den Text an Nova (zweiter Wert: wurde er gesprochen?). Antwort: Wurde er angenommen?
    let senden: (String, Bool) -> Bool

    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var zuhoerer: Zuhoerer
    @Environment(\.colorScheme) private var schema
    @State private var text = ""
    @State private var vorDemSprechen = ""
    @State private var gesprochen = false
    @State private var fehlt: ErlaubnisArt?

    private enum Knopf {
        case sprechen, senden, stopp
    }

    private var farbe: Tiefblau { .fuer(schema) }
    private var leer: Bool { Gespraech.bereinigt(text).isEmpty }

    private var knopf: Knopf {
        if zuhoerer.hoert { return .stopp }
        return (tippt.wrappedValue || !leer) ? .senden : .sprechen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            hinweis
            HStack(alignment: .bottom, spacing: 12) {
                TextField("Schreib an Nova", text: $text,
                          prompt: Text(zuhoerer.hoert ? "Ich höre zu …" : "Schreib an Nova").foregroundStyle(farbe.tinte2),
                          axis: .vertical)
                    .lineLimit(1...5)
                    .focused(tippt)
                    .font(.body)
                    .foregroundStyle(farbe.tinte)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .frame(minHeight: Mass.knopf)
                    .glas(ecke: Mass.knopf / 2)
                    .disabled(zuhoerer.hoert)
                rundknopf
            }
        }
        .padding(.horizontal, Mass.abstand)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [farbe.grund3.opacity(0), farbe.grund3.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
        .animation(.novaHerein, value: knopf)
        .onChange(of: zuhoerer.gehoert) { _, neu in
            text = Diktat.zusammen(vorher: vorDemSprechen, gesprochen: neu)
            if !neu.isEmpty {
                gesprochen = true
            }
        }
        .onChange(of: tippt.wrappedValue) { _, tipptJetzt in
            if tipptJetzt, !zuhoerer.hoert {
                zuhoerer.abbrechen()       // ein verspätetes Schlusswort soll nichts Getipptes überschreiben
            }
        }
    }

    private var rundknopf: some View {
        let gefuellt = knopf != .sprechen
        let gesperrt = knopf == .senden && (leer || !bereit)
        return Button(action: tippen) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(gefuellt ? farbe.aufAktion : farbe.tinte)
                .frame(width: Mass.knopf, height: Mass.knopf)
                .background(Circle().fill(farbe.aktion).opacity(gefuellt ? 1 : 0))
                .glasRund()
        }
        .buttonStyle(.plain)
        .disabled(gesperrt)
        .opacity(gesperrt ? 0.45 : 1)
        .accessibilityLabel(name)
    }

    private var symbol: String {
        switch knopf {
        case .sprechen: return "mic"
        case .senden: return "arrow.up"
        case .stopp: return "stop.fill"
        }
    }

    private var name: String {
        switch knopf {
        case .sprechen: return "Sprechen"
        case .senden: return "Senden"
        case .stopp: return "Fertig gesprochen"
        }
    }

    /// Ein Satz über der Zeile, nur wenn es etwas zu sagen gibt.
    @ViewBuilder
    private var hinweis: some View {
        if zuhoerer.hoert {
            hinweisText("Ich höre zu. Noch nichts gesendet.")
        } else if let meldung = zuhoerer.meldung {
            hinweisText(meldung)
        } else if let fehlt {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                hinweisText("\(fehlt.titel) ist nicht erlaubt.")
                NavigationLink(value: fehlt) {
                    Text("Ändern")
                        .font(.footnote.weight(.semibold))
                        .underline()
                        .foregroundStyle(farbe.tinte)
                        .frame(minHeight: Mass.fingerziel)
                }
            }
        }
    }

    private func hinweisText(_ satz: String) -> some View {
        Text(satz)
            .font(.footnote)
            .foregroundStyle(farbe.tinte2)
            .padding(.leading, 20)
    }

    private func tippen() {
        switch knopf {
        case .stopp:
            zuhoerer.beenden()
        case .senden:
            zuhoerer.abbrechen()
            if senden(text, gesprochen) {
                text = ""
                gesprochen = false
            }
        case .sprechen:
            Task {
                await sprechen()
            }
        }
    }

    private func sprechen() async {
        let noetig: [ErlaubnisArt] = [.mikrofon, .sprache]
        for art in noetig where erlaubnisse.stand(art) == .offen {
            await erlaubnisse.fragen(art)
        }
        fehlt = noetig.first { erlaubnisse.stand($0) != .erlaubt }
        guard fehlt == nil else { return }
        vorDemSprechen = text
        zuhoerer.starten()
    }
}
