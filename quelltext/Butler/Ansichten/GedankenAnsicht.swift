// Nova · Eine Frage oder eine Karte. Es gibt keinen Weg von hier zu
// anderen Diensten, zu einer Nachricht oder einem Schaltauftrag.
import SwiftUI

struct GedankenAnsicht: View {
    var ausChat = false
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var sprecher: Sprecher
    @EnvironmentObject private var zuhoerer: Zuhoerer
    @Environment(\.colorScheme) private var schema
    @Environment(\.scenePhase) private var phase
    @FocusState private var tippt: Bool
    private var text: String {
        get { nova.gedankenText }
        nonmutating set { nova.gedankenText = newValue }
    }
    private var entwurf: Entwurf {
        get { nova.gedankenKarte }
        nonmutating set { nova.gedankenKarte = newValue }
    }
    @State private var bearbeiten = false
    @State private var hinweis = ""
    @State private var sichtbar = false
    private var arbeit: Task<Void, Never>? {
        get { nova.gedankenArbeit }
        nonmutating set { nova.gedankenArbeit = newValue }
    }
    @State private var bestaetigtGerade = false
    private var farbe: Tiefblau { .fuer(schema) }
    private var leer: Bool { entwurf.punkte.isEmpty && entwurf.frage.isEmpty && entwurf.platz.isEmpty }
    private var gesperrt: Bool { arbeit != nil || bestaetigtGerade || nova.basisLaedt || mappe.arbeitet }

    var body: some View {
        List {
            if !nova.schreibHinweis.isEmpty {
                Text(nova.schreibHinweis).font(.footnote)
            }
            if !hinweis.isEmpty || !sprecher.hinweis.isEmpty {
                Section {
                    Text(sprecher.hinweis.isEmpty ? hinweis : sprecher.hinweis)
                        .font(.subheadline)
                }.listRowBackground(farbe.flaeche)
            }
            if let pause = mappe.plan.pause {
                Section("Wieder aufnehmen") {
                    Text(pause.meldung)
                    DisclosureGroup("Ursprünglicher Text") {
                        Text(verbatim: pause.text).font(.body).textSelection(.enabled)
                    }
                    if pause.hatBeleg && nova.basis?.fortsetzen != true && pause.versuche > 0 {
                        Text("Die frühere Serverversion kann den Stand nicht klären. Der Text bleibt hier lesbar. Bitte nicht noch einmal senden.")
                            .font(.footnote)
                    }
                    if pause.phase == .ergebnis {
                        Button("Karte ansehen") {
                            guard leer, text.isEmpty, !gesperrt else { return }
                            uebernehmen(pause)
                        }.disabled(!leer || !text.isEmpty || gesperrt)
                    } else {
                        Button("Als Entwurf zurückholen") {
                            guard text.isEmpty, !gesperrt else { return }
                            Task {
                                let sicher = await mappe.anhalten(nova, pause)
                                guard sicher, text.isEmpty, mappe.plan.pause == pause else {
                                    hinweis = "Der Auftrag bleibt erhalten. Bitte prüfe seinen Stand."
                                    return
                                }
                                text = pause.text
                                if nova.entwuerfeSichern() { mappe.vormerken(nil) }
                            }
                        }.disabled(!text.isEmpty || gesperrt)
                    }
                }
            }
            if nova.davor != nil {
                Button {
                    if let alt = nova.davor {
                        sprecher.stopp()
                        entwurf = alt
                        nova.davor = nil
                        bearbeiten = false
                        hinweis = "Die vorige Karte ist wieder da."
                    }
                } label: { Label("Letzte Änderung zurücknehmen", systemImage: "arrow.uturn.backward") }
                .disabled(gesperrt || zuhoerer.hoert || !text.isEmpty)
            }
            if leer { anfang } else { karte }
        }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .foregroundStyle(farbe.tinte)
        .navigationTitle("Gedanken ordnen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) { eingabe }
        .task {
            if ausChat, let gesprochen = nova.startAbholen() {
                guard !Task.isCancelled, phase == .active, !gesperrt, leer, !text.isEmpty,
                      nova.basis != nil else { return }
                if sortieren(text, vorlesen: gesprochen) { text = ""; nova.entwuerfeSichern() }
            } else if arbeit == nil {
                await nova.basisLaden()
            }
        }
        .onAppear { sichtbar = true }
        .onDisappear {
            sichtbar = false
            sprecher.stopp()
            zuhoerer.abbrechen()
        }
    }

    private var anfang: some View {
        Section {
            Text("Eine Sache nach der anderen.").font(.title3.weight(.semibold))
            Text("Erzähl einfach drauflos. Pausen sind okay. Mit dem Mikrofon kannst du weitersprechen. Der Pfeil schickt deinen Text an Claude.")
            Text("Nur was du hier eingibst und die aktuelle Karte. Keine Zugänge oder fremden Daten nennen.")
                .font(.footnote).foregroundStyle(farbe.tinte2)
            if let warten = nova.basis?.spaeter, !warten.isEmpty {
                Text("Später").font(.body.weight(.semibold))
                ForEach(warten) { karte in
                    Button {
                        guard !gesperrt else { return }
                        nova.davor = nil
                        entwurf = Entwurf(punkte: karte.punkte, platz: karte.platz)
                        hinweis = ""
                    } label: {
                        Label(karte.punkte.first?.titel ?? "Gespeicherte Karte", systemImage: "clock")
                    }.disabled(gesperrt || !text.isEmpty || zuhoerer.hoert)
                }
            }
            NavigationLink(value: MeineSeite.aufgaben) {
                Label("Meine Aufgaben", systemImage: "checklist")
            }
        }.listRowBackground(farbe.flaeche)
    }

    @ViewBuilder private var karte: some View {
        Section {
            if !entwurf.frage.isEmpty {
                Text(entwurf.frage).font(.title3.weight(.semibold))
                Text("Antworte unten mit einem Satz.").font(.footnote)
            } else if let erster = entwurf.punkte.first {
                Text("Dein nächster Schritt").font(.subheadline.weight(.semibold)).foregroundStyle(farbe.tinte2)
                Text(verbatim: erster.schritt).font(.title3.weight(.semibold))
            }
            if sprecher.wahl != "aus" && !entwurf.lesetext.isEmpty {
                Button(sprecher.spricht ? "Stopp" : "Karte vorlesen") {
                    if sprecher.spricht { sprecher.stopp() } else { sprecher.lies(entwurf.lesetext, mit: nova) }
                }.disabled(gesperrt || zuhoerer.hoert)
            }
        }.listRowBackground(farbe.flaeche)
        ForEach(entwurf.zeilen) { zeile in
            Section {
                if bearbeiten {
                    felder(zeile.id)
                } else {
                    Text(verbatim: zeile.punkt.kurz).font(.footnote).foregroundStyle(farbe.tinte2)
                    Text(verbatim: zeile.punkt.titel).font(.body.weight(.semibold))
                    if zeile.id > 0 { Text(verbatim: zeile.punkt.schritt).font(.subheadline) }
                }
            }.listRowBackground(farbe.flaeche).disabled(gesperrt)
        }
        Section {
            if !entwurf.punkte.isEmpty && entwurf.frage.isEmpty && !bearbeiten {
                Button {
                    entscheiden(.ja)
                } label: {
                    Label("Ja, übernehmen mit Face ID", systemImage: "faceid")
                }
                Button("Später entscheiden") { entscheiden(.spaeter) }
            }
            if !entwurf.punkte.isEmpty {
                Button(bearbeiten ? "Änderungen ansehen" : "Ändern") {
                    sprecher.stopp()
                    if !bearbeiten { nova.davor = entwurf }
                    bearbeiten.toggle()
                    hinweis = ""
                }
            }
            if !entwurf.platz.isEmpty {
                Button("Zurück zu den Karten") { loslassen() }
            }
            Button("Nein, verwerfen") { entscheiden(.nein) }
            Button("Aktualisieren") { Task { await nova.basisLaden(); hinweis = nova.basisMeldung } }
        } footer: {
            Text("Ein Ja speichert die gezeigten Punkte unter „Meine Aufgaben“. Termine bleiben Vorschläge. Es wird nichts verschickt oder gebucht. Nur gespeicherte Karten bleiben nach dem Schließen erhalten.")
        }
        .listRowBackground(farbe.flaeche)
        .disabled(gesperrt || zuhoerer.hoert || !text.isEmpty)
    }

    private func feld(_ index: Int, _ pfad: WritableKeyPath<Gedanke, String>) -> Binding<String> {
        Binding(get: {
            entwurf.punkte.indices.contains(index) ? entwurf.punkte[index][keyPath: pfad] : ""
        }, set: { neu in
            guard entwurf.punkte.indices.contains(index) else { return }
            entwurf.punkte[index][keyPath: pfad] = neu
        })
    }

    @ViewBuilder private func felder(_ index: Int) -> some View {
        Picker("Art", selection: feld(index, \.art)) {
            Text("Aufgabe").tag("Aufgabe")
            Text("Termin").tag("Termin")
            Text("Idee").tag("Idee")
            Text("Wunsch").tag("Wunsch")
        }
        TextField("Titel", text: feld(index, \.titel), prompt: nil, axis: .vertical)
        TextField("Wann, falls bekannt", text: feld(index, \.wann), prompt: nil, axis: .vertical)
        TextField("Erster Schritt", text: feld(index, \.schritt), prompt: nil, axis: .vertical)
        Button("Punkt weglassen") { weglassen(index) }
    }

    private var eingabe: some View {
        VStack(spacing: 0) {
            if arbeit != nil {
                HStack {
                    ProgressView()
                    Text("Ich sortiere …")
                    Button(mappe.arbeitet ? "Später ansehen" : "Stopp") {
                        arbeit?.cancel()
                        arbeit = nil
                        hinweis = mappe.plan.pause?.hatBeleg == true
                            ? "Ich frage den Stand später ab. Tippe nicht noch einmal auf Senden."
                            : "Abgebrochen. Prüfe deinen Text vor dem erneuten Senden."
                    }
                }
            } else if bestaetigtGerade {
                ProgressView()
            } else if !text.isEmpty && !zuhoerer.hoert && !zuhoerer.wartet {
                Button("Eingabe verwerfen") {
                    zuhoerer.abbrechen()
                    text = ""
                    hinweis = ""
                }.font(.footnote)
            } else if !leer && !zuhoerer.hoert {
                Text("Du kannst unten auch sagen, was anders sein soll.")
                    .font(.footnote).foregroundStyle(farbe.tinte2)
            }
            Chatzeile(tippt: $tippt, bereit: !gesperrt, text: Binding(get: { text }, set: { text = $0 }), gedanken: true) { roh, gesprochen in
                sortieren(roh, vorlesen: gesprochen)
            }.disabled(gesperrt)
        }
    }

    private func weglassen(_ index: Int) {
        sprecher.stopp()
        nova.davor = entwurf
        entwurf.entferne(index)
        if entwurf.punkte.isEmpty {
            bearbeiten = false
            if entwurf.platz.isEmpty && entwurf.frage.isEmpty { entwurf = Entwurf() }
        }
    }

    private func kommando(_ roh: String) -> Bool {
        switch Entwurf.befehl(roh) {
        case "stopp", "stop":
            sprecher.stopp()
            hinweis = "Gestoppt. Nichts übernommen."
        case "anders" where !entwurf.punkte.isEmpty:
            nova.davor = entwurf
            bearbeiten = true
            hinweis = "Was soll anders sein?"
        case "vergiss den letzten punkt" where !entwurf.punkte.isEmpty:
            weglassen(entwurf.punkte.count - 1)
            hinweis = "Letzter Punkt weggelassen."
        default: return false
        }
        return true
    }

    private func uebernehmen(_ p: Sortierpause) {
        guard p.phase == .ergebnis, mappe.plan.pause == p, leer, text.isEmpty else { return }
        nova.davor = nil
        entwurf = Entwurf(punkte: p.punkte, frage: p.frage, ursprung: p.frage.isEmpty ? "" : p.text)
        if nova.entwuerfeSichern() {
            if !mappe.vormerken(nil) { hinweis = mappe.meldung }
        }
    }

    private func sortieren(_ roh: String, vorlesen: Bool) -> Bool {
        guard !gesperrt else { return false }
        let neu = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        if kommando(neu) { return true }
        let bisher = entwurf.kontext
        guard !neu.isEmpty, Gespraech.passt(neu), bisher.unicodeScalars.count <= 15_000 else {
            hinweis = "Bitte kürze die Eingabe oder ändere die Karte direkt."
            return false
        }
        sprecher.stopp()
        tippt = false
        hinweis = ""
        if leer, nova.basis?.fortsetzen == true {
            guard mappe.plan.pause == nil else {
                hinweis = "Hier wartet noch eine Sortierung. Dein neuer Text bleibt stehen."
                return false
            }
            let p = Sortierpause.eingang(neu, jetzt: Date())
            guard mappe.vormerken(p) else { hinweis = mappe.meldung; return false }
            if text == roh { text = ""; nova.entwuerfeSichern() }
            arbeit = Task {
                await mappe.weiter(nova)
                guard !Task.isCancelled else { return }
                arbeit = nil
                guard let stand = mappe.plan.pause, stand.id == p.id, stand.phase == .ergebnis,
                      leer, text.isEmpty else { return }
                uebernehmen(stand)
                if vorlesen && sichtbar && phase == .active && Morgenblick.offen(Date()) {
                    sprecher.lies(entwurf.lesetext, mit: nova)
                }
            }
            return false
        }
        arbeit = Task {
            let antwort = await nova.ordnen(text: neu, bisher: bisher)
            guard !Task.isCancelled else { return }
            arbeit = nil
            guard let antwort else {
                hinweis = "Keine Antwort. Dein Text bleibt hier."
                return
            }
            if antwort.pause == true, leer, text == roh, mappe.plan.pause == nil,
               mappe.vormerken(Sortierpause(text: neu, jetzt: Date())) {
                text = ""
                hinweis = "Ich habe die Sortierung für später vorgemerkt."
                return
            }
            if !antwort.hinweis.isEmpty { hinweis = antwort.hinweis; return }
            guard !antwort.punkte.isEmpty || !antwort.frage.isEmpty else {
                hinweis = "Ich konnte noch keinen klaren Punkt finden. Dein Text bleibt hier."
                return
            }
            if !leer { nova.davor = entwurf }
            if antwort.frage.isEmpty {
                entwurf.ursprung = ""
            } else {
                entwurf.ursprung = [entwurf.ursprung, neu].filter { !$0.isEmpty }.joined(separator: " ")
            }
            entwurf.punkte = antwort.punkte
            entwurf.frage = antwort.frage
            bearbeiten = false
            if text == roh { text = "" }
            nova.entwuerfeSichern()
            if vorlesen && sichtbar && phase == .active && Morgenblick.offen(Date()) { sprecher.lies(entwurf.lesetext, mit: nova) }
        }
        // Der Text bleibt bei Fehlern und Unterbrechungen in der Eingabe.
        return false
    }

    private func loslassen() {
        sprecher.stopp()
        entwurf = Entwurf()
        nova.davor = nil
        hinweis = ""
        bearbeiten = false
    }

    private func entscheiden(_ wahl: Kartenwahl) {
        sprecher.stopp()
        if wahl == .nein && entwurf.platz.isEmpty { loslassen(); return }
        guard !gesperrt, let stand = nova.basis else { return }
        if let problem = entwurf.problem(stand, wahl: wahl) { hinweis = problem; return }
        guard let plan = entwurf.plan(stand, wahl) else {
            hinweis = "Bitte kürze die Karte."
            return
        }
        bestaetigtGerade = true
        Task {
            let ok = await nova.basisLaden(plan)
            if ok { loslassen(); nova.entwuerfeSichern() }
            hinweis = nova.basisMeldung
            bestaetigtGerade = false
        }
    }
}
