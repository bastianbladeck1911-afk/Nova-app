// Nova · Mein Bereich. Kein freies Eingabefeld für Zugänge.
// Alle Änderungen zeigen den genauen Auftrag vor der Unterschrift.
import SwiftUI

struct AnmeldenAnsicht: View {
    @State private var neuVerbinden = false
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    var body: some View {
        let f = Tiefblau.fuer(schema)
        ZStack {
            TiefblauGrund()
            VStack(spacing: 22) {
                Image(systemName: "faceid").font(.largeTitle)
                Text("Willkommen bei Nova").font(.title2.weight(.semibold))
                Text(nova.basisMeldung.isEmpty ? "Öffne deinen persönlichen Bereich." : nova.basisMeldung)
                    .foregroundStyle(f.tinte2).multilineTextAlignment(.center)
                if nova.basisLaedt {
                    ProgressView()
                } else if neuVerbinden {
                    Text("Nur die Verbindung auf diesem Gerät entfernen? Danach brauchst du den Nova-Server zum erneuten Verbinden. Deine Aufgaben bleiben erhalten. Der alte Eintrag kann danach unter „Deine Geräte“ stehen. Sperre ihn nur, wenn du ihn sicher erkennst.")
                        .multilineTextAlignment(.center)
                    Button("Ja, Verbindung auf diesem Gerät entfernen") { nova.entkoppeln() }
                    Button("Abbrechen") { neuVerbinden = false }
                } else {
                    Button {
                        Task { await nova.anmelden() }
                    } label: {
                        Text("Mit Face ID anmelden")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(f.aufAktion)
                            .background(Capsule().fill(f.aktion))
                    }
                    .buttonStyle(.plain)
                    Text("Bis zu 15 Minuten. Beim Verlassen wirst du abgemeldet.")
                        .font(.footnote).foregroundStyle(f.tinte2).multilineTextAlignment(.center)
                    Button("Gerät neu verbinden") { neuVerbinden = true }
                }
            }
            .padding(28)
            .foregroundStyle(f.tinte)
        }
        .onChange(of: phase, initial: true) { _, neu in
            if neu == .background { neuVerbinden = false }
            if neu == .active && !neuVerbinden { nova.beimOeffnenAnmelden() }
        }
    }
}

struct FundamentAnsicht: View {
    let seite: MeineSeite
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    @EnvironmentObject private var mappe: Tagesmappe
    @State private var uebernahme: Tagesaufgabe?
    @State private var titel = ""
    @State private var plan: BasisPlan?
    @State private var archiv = false
    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        List {
            if let plan {
                bestaetigung(plan)
            } else if let stand = nova.basis {
                if !nova.basisMeldung.isEmpty {
                    Section {
                        Text(nova.basisMeldung)
                    }.listRowBackground(farbe.flaeche)
                }
                inhalt(stand)
                Section {
                    Button {
                        Task { await nova.basisLaden() }
                    } label: { Label("Aktualisieren", systemImage: "arrow.clockwise") }
                } footer: {
                    Text("Ein Testkonto enthält nur Beispiele. Meine Post und die iCloud-Auswahl haben jeweils eigene Freigaben.")
                }.listRowBackground(farbe.flaeche)
            } else {
                Text("Bitte zuerst anmelden.")
            }
        }
        .disabled(nova.basisLaedt)
        .overlay { if nova.basisLaedt { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .foregroundStyle(farbe.tinte)
        .navigationTitle(seite.titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await nova.basisLaden() }
    }

    @ViewBuilder private func inhalt(_ s: MeineBasis) -> some View {
        switch seite {
        case .konten: konten(s)
        case .ki: ki(s)
        case .aufgaben: aufgaben(s)
        case .schutz: schutz(s)
        }
    }

    private func bestaetigung(_ p: BasisPlan) -> some View {
        Section {
            Text(p.frage).font(.title3.weight(.semibold))
            Button {
                Task {
                    let ok = await nova.basisLaden(p)
                    if ok && p.wunsch.aktion == "merken" { titel = "" }
                    plan = nil
                }
            } label: { Label("Ja, mit Face ID", systemImage: "faceid") }
            Button("Abbrechen") { plan = nil }
        } header: {
            Text("Deine Bestätigung").textCase(nil)
        } footer: {
            Text("Dein Ja gilt einmal für diese Auswahl.")
        }.listRowBackground(farbe.flaeche)
    }

    @ViewBuilder private func konten(_ s: MeineBasis) -> some View {
        Section {
            NavigationLink { BankAutoAnsicht() } label: { Label("Bank und Auto · Beispiele", systemImage: "building.columns") }
            NavigationLink { PostAnsicht() } label: { Label("Meine Post", systemImage: "envelope") }
            NavigationLink { PrivatwahlAnsicht() } label: { Label("Meine iCloud-Auswahl", systemImage: "calendar") }
        }.listRowBackground(farbe.flaeche)
        ForEach(s.konten) { k in
            Section {
                LabeledContent(k.titel, value: k.stand)
                if k.verbunden {
                    Button(k.lesen ? "Lesen pausieren" : "Lesen erlauben") {
                        plan = BasisPlan(s, k.lesen ? "Lesen für \(k.titel) pausieren?" : "Lesen für \(k.titel) erlauben?",
                                         k.lesen ? "pausieren" : "erlauben", k.name)
                    }
                    Button("Verbindung prüfen") {
                        plan = BasisPlan(s, "Zugriff auf \(k.titel) mit Testdaten prüfen?", "pruefen", k.name)
                    }
                    Button("Trennen") {
                        plan = BasisPlan(s, "\(k.titel) trennen und den Zugriff widerrufen?", "trennen", k.name)
                    }
                } else {
                    Button {
                        plan = BasisPlan(s, "\(k.titel) mit erfundenen Daten nur zum Lesen verbinden?", "verbinden", k.name)
                    } label: { Label("Testkonto verbinden", systemImage: "plus.circle") }
                }
            } footer: {
                Text(k.name == "post" ? "Zwei erfundene Nachrichten." : "Drei erfundene Termine.")
            }.listRowBackground(farbe.flaeche)
        }
    }

    @ViewBuilder private func ki(_ s: MeineBasis) -> some View {
        Section {
            LabeledContent("Gewählt", value: s.anzeige)
            Button("Kurzantwort") { plan = BasisPlan(s, "Für Probeläufe die kurze Form wählen?", "ki", "kurz") }
            Button("Ganzer Satz") { plan = BasisPlan(s, "Für Probeläufe ganze Sätze wählen?", "ki", "satz") }
            Button("Ausschalten") { plan = BasisPlan(s, "Probeläufe anhalten?", "ki", "aus") }
        } header: {
            Text("Zwei KI-Nachbildungen").textCase(nil)
        } footer: {
            Text("Beide laufen auf dem Nova-Server. Sie bekommen nur eine Zahl. Dein bestehender Chat bleibt wie bisher.")
        }.listRowBackground(farbe.flaeche)
        Section {
            LabeledContent("Verbraucht", value: "\(s.verbrauch) von \(s.grenze)")
            LabeledContent("Noch möglich", value: "\(s.rest)")
            Button("Pausieren") { plan = BasisPlan(s, "Die Grenze auf null setzen?", "grenze", "0") }
            Button("5 erlauben") { plan = BasisPlan(s, "Insgesamt fünf Probeläufe erlauben?", "grenze", "5") }
            Button("10 erlauben") { plan = BasisPlan(s, "Insgesamt zehn Probeläufe erlauben?", "grenze", "10") }
            Button("20 erlauben") { plan = BasisPlan(s, "Insgesamt zwanzig Probeläufe erlauben?", "grenze", "20") }
            Button("Zähler neu starten") { plan = BasisPlan(s, "Den Zähler für Probeläufe auf null setzen?", "erneuern") }
        } header: {
            Text("Kostenlose Probeläufe").textCase(nil)
        } footer: {
            Text("Bei Erreichen der Grenze wartet die Aufgabe auf dein neues Ja. Es gibt keine automatische Nachbuchung.")
        }.listRowBackground(farbe.flaeche)
    }

    @ViewBuilder private func aufgaben(_ s: MeineBasis) -> some View {
        Section {
            NavigationLink { TagesplanAnsicht() } label: {
                Label("Mein Tag", systemImage: "list.bullet.clipboard")
            }
            Text("Aufgaben hinzufügen, ändern, verschieben, pausieren und wiederholen.").font(.footnote)
        }.listRowBackground(farbe.flaeche)
        .sheet(item: $uebernahme) { wahl in Tageseditor(aufgabe: wahl) }
        let kurz = titel.trimmingCharacters(in: .whitespacesAndNewlines)
        Section {
            TextField("Auf dem Nova-Server merken", text: $titel, prompt: nil, axis: .vertical)
            Button {
                plan = BasisPlan(s, "„\(kurz)“ als Aufgabe speichern?", "merken", titel: kurz)
            } label: { Label("Auf dem Server hinzufügen", systemImage: "plus.circle") }
                .disabled(kurz.isEmpty || kurz.unicodeScalars.count > 100)
            Button(archiv ? "Zu meinen Aufgaben" : "Archiv öffnen") { archiv.toggle() }
        } footer: {
            Text("Bis zu 100 Zeichen. Keine Zugangsdaten eintragen. Du entscheidest selbst, was erledigt wird.")
        }.listRowBackground(farbe.flaeche)
        let liste = s.aufgaben.filter { ($0.status == "archiv") == archiv }
        if liste.isEmpty {
            Text(archiv ? "Das Archiv ist leer." : "Hier ist gerade nichts offen.").listRowBackground(farbe.flaeche)
        }
        ForEach(liste) { a in
            Section {
                Text(a.titel).font(.body.weight(.semibold))
                if let p = a.gedanke {
                    Text(p.kurz).font(.footnote).foregroundStyle(farbe.tinte2)
                    if a.offen { Text("Erster Schritt · " + p.schritt) }
                }
                Text(a.stand).foregroundStyle(farbe.tinte2)
                if archiv {
                    Button("Zurückholen") { plan = BasisPlan(s, "„\(a.titel)“ zurückholen?", "zurueck", a.platz) }
                } else {
                    if a.offen {
                        if !mappe.plan.punkte.contains(where: { $0.quelle == a.platz }) {
                            Button("Kopie in Mein Tag planen") {
                                uebernahme = Tagesaufgabe(titel: a.titel, naechster: a.gedanke?.schritt ?? "", quelle: a.platz)
                            }
                        } else {
                            NavigationLink("Kopie in Mein Tag öffnen") { TagesplanAnsicht() }
                        }
                        Button("Als erledigt markieren") {
                            plan = BasisPlan(s, "„\(a.titel)“ als erledigt markieren?", "erledigt", a.platz)
                        }
                        if s.kannZaehlen && s.konten.contains(where: { $0.lesen }) {
                            ForEach(s.konten.filter { $0.lesen }) { k in
                                Button("Probe mit \(k.titel)") {
                                    plan = BasisPlan(s, "Für „\(a.titel)“ die Einträge in \(k.titel) zählen und mit „\(s.anzeige)“ abschließen?", k.name, a.platz)
                                }
                            }
                        } else {
                            Text(s.kannZaehlen ? "Für einen Probelauf zuerst ein Testkonto verbinden." : "Probeläufe sind pausiert. Unter KI kannst du sie wieder erlauben.")
                                .font(.footnote).foregroundStyle(farbe.tinte2)
                        }
                    }
                    Button("Ins Archiv") { plan = BasisPlan(s, "„\(a.titel)“ ins Archiv legen?", "archiv", a.platz) }
                }
            }.listRowBackground(farbe.flaeche)
        }
    }

    @ViewBuilder private func schutz(_ s: MeineBasis) -> some View {
        Section {
            LabeledContent("Vorgabe für Zusatzkosten", value: "0 €")
            LabeledContent("Ruhezeit", value: s.ruhe == "lang" ? "21 bis 9 Uhr" : "22 bis 8 Uhr")
            Button(s.ruhe == "lang" ? "22 bis 8 Uhr wählen" : "21 bis 9 Uhr wählen") {
                let lang = s.ruhe != "lang"
                plan = BasisPlan(s, lang ? "Von 21 bis 9 Uhr Ruhe halten?" : "Von 22 bis 8 Uhr Ruhe halten?",
                                 "ruhe", lang ? "lang" : "normal")
            }
        } footer: {
            Text("Gilt für den Testbereich. Dieser verschickt keine Mitteilungen. Geld, Steckdosen und fremde Daten bleiben gesperrt.")
        }.listRowBackground(farbe.flaeche)
        Section {
            Button("Aufgaben und Einstellungen sichern") {
                plan = BasisPlan(s, s.sicherung ? "Die vorhandene Testsicherung ersetzen?" : "Eine Testsicherung erstellen?", "sichern")
            }
            if s.sicherung {
                Button("Zurückholen") {
                    plan = BasisPlan(s, "Ruhezeit und Grenze wiederherstellen und gesicherte Aufgaben aus dem Archiv holen? Konten und Freigaben bleiben unverändert.", "wiederholen")
                }
            }
        } header: { Text("Sicherung auf dem Nova-Server").textCase(nil) }
        footer: { Text("Diese Kopie hilft bei versehentlichen Änderungen. Bei einem Geräteausfall brauchst du eine getrennte Sicherung.") }
        .listRowBackground(farbe.flaeche)
        Section {
            if s.andere.isEmpty { Text("Nur dieses Gerät ist verbunden.") }
            ForEach(s.andere) { g in
                Button("\(g.name) sperren") {
                    plan = BasisPlan(s, "\(g.name) sperren? Für erneuten Zugang musst du es neu verbinden.", "sperren", g.platz)
                }
            }
            Button("Jetzt abmelden") { nova.sperren() }
        } header: { Text("Deine Geräte").textCase(nil) }
        footer: { Text("Beim Verlassen der App wirst du abgemeldet. Ein altes Gerät kann nach dem erneuten Verbinden doppelt erscheinen. Sperre nur Geräte, die du sicher erkennst. Wenn du kein zweites Gerät hast, ist die Sperre am Nova-Server möglich.") }
        .listRowBackground(farbe.flaeche)
    }
}
