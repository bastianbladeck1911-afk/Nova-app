// Die Chatzeile am unteren Rand (Auftrag 023; seit Auftrag 025 geht der Text an Nova auf dem Mini-PC). Rechts ein runder Knopf, der sich wandelt:
// Mikrofon, solange die Zeile leer und die Tastatur zu ist; Senden, sobald getippt wird; Stopp, solange Nova zuhört.
// Die Zeile rutscht mit der Tastatur nach oben (das macht das iPhone selbst).
// Um Mikrofon und Spracherkennung wird erst beim ersten Tipp auf das Mikrofon gefragt.
import SwiftUI

struct Chatzeile: View {
    var tippt: FocusState<Bool>.Binding
    /// Ist die App mit Nova verbunden? Sonst bleibt der Senden-Knopf gesperrt, und der Text bleibt stehen.
    let bereit: Bool
    @Binding var text: String
    var gedanken = false
    var mikrofonStart = false
    @State private var verarbeitet = false
    /// Schickt den Text an Nova (zweiter Wert: wurde er gesprochen?). Nur sofort verarbeitete Befehle dürfen die Zeile gleich leeren.
    let senden: (String, Bool) -> Bool

    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var zuhoerer: Zuhoerer
    @Environment(\.colorScheme) private var schema
    @EnvironmentObject private var sprecher: Sprecher
    @Environment(\.scenePhase) private var phase
    @State private var sichtbar = false
    @State private var gesprochen = false
    @State private var gross = false
    @State private var fehlt: ErlaubnisArt?

    private enum Knopf {
        case sprechen, senden, stopp
    }

    private var farbe: Tiefblau { .fuer(schema) }
    private var platzhalter: String { gedanken ? "Was geht dir durch den Kopf?" : "Frag Nova …" }
    private var leer: Bool { Gespraech.bereinigt(text).isEmpty }

    private var knopf: Knopf {
        if zuhoerer.hoert { return .stopp }
        return (tippt.wrappedValue || !leer) ? .senden : .sprechen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            hinweis
            if text.count > 160 && !zuhoerer.hoert && !zuhoerer.wartet {
                Button { gross = true; tippt.wrappedValue = false } label: {
                    Label("Ganzen Text prüfen · " + String(text.count) + " Zeichen", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(KP.dm(13,fett: true))
                }.frame(minHeight: 40)
            }
            HStack(alignment: .bottom, spacing: 12) {
                TextField(platzhalter, text: $text,
                          prompt: Text(zuhoerer.hoert ? "Ich höre zu …" : platzhalter).foregroundStyle(farbe.tinte2),
                          axis: .vertical)
                    .lineLimit(1...5)
                    .focused(tippt)
                    .font(KP.dm(17))
                    .foregroundStyle(farbe.tinte)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
                    .frame(minHeight: Mass.knopf)
                    .glas(ecke: Mass.knopf / 2)
                    .disabled(!bereit || zuhoerer.hoert || zuhoerer.wartet)
                if knopf == .senden && bereit && !leer && !zuhoerer.wartet {
                    Button {
                        tippt.wrappedValue = false
                        Task { await sprechen() }
                    } label: {
                        Image(systemName: "mic").frame(width: Mass.fingerziel, height: Mass.knopf)
                    }.accessibilityLabel("Weitersprechen")
                }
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
        .sheet(isPresented: $gross) {
            NavigationStack {
                VStack(alignment: .leading) {
                    Text(Gespraech.passt(text) ? "Änderungen bleiben im Entwurf." : "Bitte vor dem Senden auf 12.000 Zeichen kürzen.")
                        .font(KP.dm(13)).foregroundStyle(.secondary)
                    TextEditor(text: $text).font(KP.dm(17)).accessibilityLabel("Vollständiger Entwurf")
                }.padding().navigationTitle("Dein Text").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { gross = false } } }
            }
        }
        .onChange(of: phase) { _, neu in if neu != .active { gross = false } }
        .onAppear {
            sichtbar = true
            guard mikrofonStart, !verarbeitet else { return }
            verarbeitet = true
            guard bereit, phase == .active, !zuhoerer.hoert && !zuhoerer.wartet else { return }
            Task { if sichtbar && phase == .active { await sprechen() } }
        }
        .onDisappear {
            sichtbar = false
            zuhoerer.abbrechen()
        }
        .onChange(of: text) { _, neu in
            if neu.isEmpty { gesprochen = false }
        }
    }

    private var rundknopf: some View {
        let gesperrt = zuhoerer.wartet || (knopf == .senden && (leer || !bereit || !Gespraech.passt(text)))
        return Button(action: tippen) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(farbe.aufAktion)
                .frame(width: Mass.knopf, height: Mass.knopf)
                .background(Circle().fill(farbe.aktion))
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
        case .senden: return gedanken ? "Gedanken sortieren" : "Senden"
        case .stopp: return "Fertig gesprochen"
        }
    }

    /// Ein Satz über der Zeile, nur wenn es etwas zu sagen gibt.
    @ViewBuilder
    private var hinweis: some View {
        if !Gespraech.passt(text) {
            hinweisText("Dein Text ist noch ganz da. Sende höchstens 12.000 Zeichen auf einmal.")
        } else if zuhoerer.wartet {
            hinweisText("Ich ergänze die letzten Wörter …")
        } else if zuhoerer.hoert {
            hinweisText(sprecher.wahl == "aus" ? "Ich höre zu. Noch nichts gesendet." :
                        "Ich höre zu. Erst der Pfeil sendet. Danach lese ich die Antwort vor.")
        } else if let meldung = zuhoerer.meldung {
            hinweisText(meldung)
        } else if let fehlt {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                hinweisText("\(fehlt.titel) ist nicht erlaubt.")
                NavigationLink(value: fehlt) {
                    Text("Ändern")
                        .font(KP.dm(13,fett: true))
                        .underline()
                        .foregroundStyle(farbe.tinte)
                        .frame(minHeight: Mass.fingerziel)
                }
            }
        }
    }

    private func hinweisText(_ satz: String) -> some View {
        Text(satz)
            .font(KP.dm(13))
            .foregroundStyle(farbe.tinte2)
            .padding(.leading, 20)
    }

    private func tippen() {
        switch knopf {
        case .stopp:
            zuhoerer.beenden()
        case .senden:
            guard bereit, !zuhoerer.wartet, Gespraech.passt(text) else { return }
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
        sprecher.stopp()
        let noetig: [ErlaubnisArt] = [.mikrofon, .sprache]
        for art in noetig where erlaubnisse.stand(art) == .offen {
            await erlaubnisse.fragen(art)
        }
        fehlt = noetig.first { erlaubnisse.stand($0) != .erlaubt }
        guard fehlt == nil, sichtbar, phase == .active, !zuhoerer.hoert, !zuhoerer.wartet else { return }
        let davor = text
        zuhoerer.starten { neu in
            guard !neu.isEmpty else { return }
            text = Diktat.zusammen(vorher: davor, gesprochen: neu)
            gesprochen = true
        }
    }
}
