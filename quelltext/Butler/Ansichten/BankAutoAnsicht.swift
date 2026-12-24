import SwiftUI

struct BankAutoAnsicht: View {
    @Environment(\.scenePhase) private var phase
    @State private var vorschau = Lesevorschau()

    var body: some View {
        List {
            Section {
                Label("Nichts verbunden", systemImage: "lock")
                Text("Du kannst hier beide Ansichten ausprobieren. Alle Zahlen sind erfunden. Es wird keine Anmeldung gestartet.")
            }

            ForEach(Lesevorschau.Dienst.allCases) { dienst in
                Section {
                    Label(dienst.rawValue, systemImage: dienst.bild).font(KP.dm(17,fett: true))
                    if dienst == .bank {
                        Text("Geplant ist nur der verfügbare Betrag eines eigenen Einzelkontos. Das kann den Dispo einschließen. Keine Umsätze und keine Zahlungen.")
                    } else {
                        Text("Geplant sind Reichweite und Ladestand. Kein Standort, keine Fahrten, keine Steuerung.")
                    }
                    DisclosureGroup("Was fehlt für die Anmeldung?") {
                        if dienst == .bank {
                            Text("Zuerst muss Enable Banking für Nova eingerichtet werden. Dann musst du dort ein eigenes Konto freigeben. Gemeinschaftskonten bleiben außen vor.")
                            Text("Wenn deine Bank weitere Rechte verlangt oder Kosten entstehen, bleibt die Verbindung aus.")
                        } else {
                            Text("Für Nova fehlt noch ein bestätigter, kostenloser Zugang für Privatnutzer. Eine Anmeldung bei Mercedes allein reicht derzeit nicht.")
                        }
                    }
                    if vorschau.beispiel == dienst {
                        Label("Beispiel mit erfundenen Daten", systemImage: "eye").font(KP.dm(15))
                        if !vorschau.pausiert {
                            ForEach(vorschau.zeilen) { zeile in
                                LabeledContent(zeile.id, value: zeile.wert)
                            }
                            Button(vorschau.sichtbar ? "Zahlen ausblenden" : "Beispielzahlen zeigen") {
                                vorschau.umschalten()
                            }
                        } else {
                            Text("Beispiel pausiert").foregroundStyle(.secondary)
                        }
                        Button(vorschau.pausiert ? "Weiter" : "Lesen pausieren") { vorschau.pause() }
                        Button("Beispiel schließen") { vorschau.trennen() }
                    } else {
                        Button("Beispiel öffnen") { vorschau.oeffnen(dienst) }
                    }
                }
            }
        }
        .navigationTitle("Bank und Auto")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: phase) { _, neu in
            if neu != .active { vorschau.trennen() }
        }
        .onDisappear { vorschau.trennen() }
    }
}
