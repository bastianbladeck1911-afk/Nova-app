// Nova · Mein Bereich. Kein freies Eingabefeld für Zugänge.
// Änderungen am Server zeigen den genauen Auftrag vor der Unterschrift.
import SwiftUI

struct AnmeldenAnsicht: View {
    @State private var neuVerbinden = false
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var nova: Nova
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @State private var beginn = Date()

    var body: some View {
        let f = Tiefblau.dunkel
        ZStack {
            Bergsee(morgen: 0)
            TimelineView(.animation(minimumInterval: 1.0/30, paused: ruhig || !nova.basisLaedt || phase != .active)) { zeit in
                Kompass(fortschritt: 0, ziel: .zero, scan: ruhig ? 0.6 : zeit.date.timeIntervalSince(beginn))
            }.ignoresSafeArea().opacity(neuVerbinden ? 0 : 1)
            if neuVerbinden { KP.tief.opacity(0.85).ignoresSafeArea() }
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 10) {
                        Text("N.O.V.A.").font(KP.titel(48)).tracking(3.8)
                            .minimumScaleFactor(0.55).lineLimit(1)
                        if nova.basisLaedt {
                            HStack {
                                KPSymbol.lock.bild(17).foregroundStyle(KP.gold)
                                Text("Mit Face ID entsperren").font(KP.dm(15))
                            }
                        } else if !nova.basisMeldung.isEmpty {
                            Text(nova.basisMeldung).multilineTextAlignment(.center)
                        }
                        if case .nichtErreichbar = nova.stand, nova.abgleich == KalenderText.wartet {
                            Text(nova.abgleich).font(KP.dm(13))
                        }
                        if !nova.basisLaedt, neuVerbinden, let warnung = nova.trennWarnung {
                            Text(warnung).multilineTextAlignment(.center)
                            Text("Melde dich besser zuerst an, sobald der Nova-Server erreichbar ist. Dann gleicht Nova alles ab.")
                                .font(KP.dm(13)).foregroundStyle(f.tinte2).multilineTextAlignment(.center)
                            Button("Abbrechen") { neuVerbinden = false }
                            Button("Trotzdem trennen", role: .destructive) { Task { await nova.trennen(trotzAusstehend: true) } }
                        } else if !nova.basisLaedt, neuVerbinden {
                            Text("Nur die Verbindung auf diesem Gerät entfernen? Danach brauchst du den Nova-Server zum erneuten Verbinden. Deine Aufgaben bleiben erhalten. Der alte Eintrag kann danach unter „Deine Geräte“ stehen. Sperre ihn nur, wenn du ihn sicher erkennst.")
                                .multilineTextAlignment(.center)
                            Button("Ja, Verbindung auf diesem Gerät entfernen") { Task { await nova.trennen() } }
                            Button("Abbrechen") { neuVerbinden = false }
                        } else if !nova.basisLaedt {
                            Button {
                                Task { await nova.anmelden() }
                            } label: {
                                Text("Mit Face ID anmelden")
                                    .font(KP.dm(17,fett: true))
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .foregroundStyle(f.aufAktion)
                                    .background(Capsule().fill(f.aktion))
                            }
                            .buttonStyle(.plain)
                            Text("Bis zu 15 Minuten. Beim Verlassen wirst du abgemeldet.")
                                .font(KP.dm(13)).foregroundStyle(f.tinte2).multilineTextAlignment(.center)
                            if case .nichtErreichbar = nova.stand {
                                Button("Lokale Aufgaben mit Face ID öffnen") { Task { await nova.lokalOeffnen() } }
                            }
                            Button("Gerät neu verbinden") { neuVerbinden = true }
                        }
                    }
                    .frame(maxWidth: 480)
                    .padding(.horizontal, 22).padding(.bottom, 24)
                    .padding(.top, max(0, geo.size.height * (neuVerbinden ? 0.08 : 0.515) - geo.safeAreaInsets.top * 0.5))
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(f.tinte).tint(KP.creme)
                    .shadow(color: KP.tief.opacity(0.72), radius: 4)
                }
                .background {
                    if !nova.basisLaedt {
                        LinearGradient(colors: [.clear, KP.tief.opacity(0.86)], startPoint: .init(x: 0.5, y: neuVerbinden ? 0 : 0.4), endPoint: .bottom)
                            .ignoresSafeArea()
                    }
                }
            }
        }
        .onChange(of: phase, initial: true) { _, neu in
            if neu == .background { neuVerbinden = false }
            if neu == .active && !neuVerbinden { nova.beimOeffnenAnmelden() }
        }
    }
}

struct FundamentAnsicht: View {
    let seite: MeineSeite
    @State private var testkonten = false
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    @EnvironmentObject private var mappe: Tagesmappe
    @State private var uebernahme: Tagesaufgabe?
    @State private var parkentwurf: Parkentwurf?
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
        .sheet(item: $parkentwurf) { entwurf in
            ParkplatzAnsicht(entwurf: entwurf)
        }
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
            Text(p.frage).font(KP.titel(21))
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
            NavigationLink { PrivatwahlAnsicht() } label: { Label("Meine iCloud-Auswahl", systemImage: "calendar") }
            NavigationLink { PostAnsicht() } label: { Label("Meine Post", systemImage: "envelope") }
        } header: {
            Text("Auf diesem iPhone").textCase(nil)
        }.listRowBackground(farbe.flaeche)
        Section {
            DisclosureGroup("Beispiele und Testkonten", isExpanded: $testkonten) {
                NavigationLink { BankAutoAnsicht() } label: { Label("Bank und Auto · Beispiele", systemImage: "building.columns") }
            }
        } header: {
            Text("Testbereich").textCase(nil)
        } footer: {
            Text("Alle Beispiele verwenden erfundene Daten.")
        }.listRowBackground(farbe.flaeche)
        if testkonten {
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
        meinTagAbschnitt()
        if !archiv { AppleAufgabenAbschnitt().listRowBackground(farbe.flaeche) }
        aufgabeMerkenAbschnitt(s)
        if let buch = nova.buch, buch.offen {
            ausstehendeAufgaben(s, buch: buch)
        } else if nova.aufgabenstand == nil {
            if !nova.basisLaedt {
                Text("Der Aufgabenstand ist unklar. Bitte aktualisieren.")
                    .listRowBackground(farbe.flaeche)
            }
        } else {
            aufgabenliste(s)
        }
    }

    private func meinTagAbschnitt() -> some View {
        Section {
            NavigationLink { TagesplanAnsicht() } label: {
                Label("Mein Tag", systemImage: "list.bullet.clipboard")
            }
            Text("Aufgaben hinzufügen, ändern, verschieben, pausieren und wiederholen.").font(KP.dm(13))
        }.listRowBackground(farbe.flaeche)
        .sheet(item: $uebernahme) { wahl in Tageseditor(aufgabe: wahl) }
    }

    private func aufgabeMerkenAbschnitt(_ s: MeineBasis) -> some View {
        let kurz = titel.trimmingCharacters(in: .whitespacesAndNewlines)
        return Section {
            TextField("Auf dem Nova-Server merken", text: $titel, prompt: nil, axis: .vertical)
            Button {
                plan = BasisPlan(s, "„\(kurz)“ als Aufgabe speichern?", "merken", titel: kurz)
            } label: { Label("Auf dem Server hinzufügen", systemImage: "plus.circle") }
                .disabled(kurz.isEmpty || kurz.unicodeScalars.count > 100)
            Button(archiv ? "Zu meinen Aufgaben" : "Archiv öffnen") { archiv.toggle() }
        } footer: {
            Text("Bis zu 100 Zeichen. Keine Zugangsdaten eintragen. Du entscheidest selbst, was erledigt wird.")
        }.listRowBackground(farbe.flaeche)
    }

    @ViewBuilder private func ausstehendeAufgaben(_ s: MeineBasis, buch: Aufgabenbuch) -> some View {
        let unbelegt: [Aenderung] = buch.ausgang.filter { nova.ohneBeleg.contains($0.nummer) }
        let konflikte: [Aenderung] = buch.ausgang.filter { $0.phase == "konflikt" }
        let sichtbar: [Eigenstand] = buch.liste.filter { $0.status != "archiv" }
        Text(buch.hinweis)
        ForEach(unbelegt, id: \.nummer) { post in
            empfangsbeleg(buch, post: post)
        }
        ForEach(konflikte, id: \.nummer) { a in
            aufgabenkonflikt(s, aenderung: a)
        }
        Button("Stand prüfen") { Task { await nova.abgleichen() } }
        ForEach(sichtbar) { a in
            LokaleAufgabenzeile(buch: buch, eintrag: a)
        }
    }

    private func empfangsbeleg(_ buch: Aufgabenbuch, post: Aenderung) -> some View {
        Section("Kein Empfangsbeleg") {
            Text(post.ziel.titel + " · " + buch.meldung(fuer: post.ziel))
            Button("Diese Änderung erneut senden") {
                Task { await nova.abgleichen(wiederholen: post) }
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder private func aufgabenkonflikt(_ s: MeineBasis, aenderung a: Aenderung) -> some View {
        if let alt = s.aufgaben.first(where: { $0.platz == a.ziel.platz }), let f = alt.fassung {
            let serverFaellig: String = alt.faellig ?? ""
            let serverText: String = "Server · \(alt.titel) · \(alt.stand) \(serverFaellig)"
            let lokalStatus: String = a.ziel.status == "fertig" ? "Erledigt" : "Offen"
            let lokalText: String = "iPhone · \(a.ziel.titel) · \(lokalStatus) \(a.ziel.termin)"
            Text(serverText)
            Text(lokalText)
            Button("Serverfassung behalten") { nova.konflikt(a, fassung:f, lokal:false) }
            if alt.offen {
                Button("iPhone-Fassung verwenden") {
                    nova.konflikt(a, fassung:f, lokal:true)
                    Task { await nova.abgleichen() }
                }
            }
        } else { Text("Ziel unklar. Lokale Fassung bleibt erhalten.") }
    }

    @ViewBuilder private func aufgabenliste(_ s: MeineBasis) -> some View {
        let liste = s.aufgaben.filter { ($0.status == "archiv") == archiv }
        if liste.isEmpty {
            Text(archiv ? "Das Archiv ist leer." : "Hier ist gerade nichts offen.").listRowBackground(farbe.flaeche)
        }
        ForEach(liste) { a in
            Section {
                Text(a.titel).font(KP.dm(17,fett: true))
                if let termin = a.faellig, a.gedanke?.wann != termin {
                    Label(termin, systemImage: "clock").font(KP.dm(15))
                }
                if let p = a.gedanke {
                    Text(p.kurz).font(KP.dm(13)).foregroundStyle(farbe.tinte2)
                    if a.offen { Text("Erster Schritt · " + p.schritt) }
                }
                Text(a.stand).foregroundStyle(farbe.tinte2)
                if archiv {
                    Button("Zurückholen") { plan = BasisPlan(s, "„\(a.titel)“ zurückholen?", "zurueck", a.platz) }
                } else {
                    if let entwurf = mappe.parkplatz(fuer: a) {
                        Button { parkentwurf = entwurf } label: {
                            Label(entwurf.aktion, systemImage: entwurf.abgeschlossen ? "checkmark.circle" :
                                  (entwurf.bisher == nil ? "bookmark" : "bookmark.fill"))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityHint(entwurf.abgeschlossen ? "Den Abschluss der Aufgabe ansehen." :
                                           "Letzten Schritt und offene Frage auf diesem iPhone ansehen oder speichern.")
                    } else if a.offen && !mappe.bereit {
                        Text("Dein lokaler Stand ist gerade nicht verfügbar.")
                            .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
                    }
                    if a.offen {
                        if !mappe.plan.punkte.contains(where: { $0.quelle == a.platz }) {
                            Button("Kopie in Mein Tag planen") {
                                uebernahme = a.tagesentwurf
                            }
                        } else {
                            NavigationLink("Kopie in Mein Tag öffnen") { TagesplanAnsicht() }
                        }
                        if s.aufgabenVersion == 1 {
                            if let b = nova.buch, let lokal = b.liste.first(where: { $0.platz == a.platz }),
                               lokal.version == a.fassung, b.darfAbhaken(lokal) {
                                Button("Auf dem iPhone abhaken") { nova.lokalAbhaken(lokal) }
                                    .buttonStyle(.borderless)
                            } else {
                                Text("Lokale Ablage nicht verfügbar. Bitte den Stand prüfen.")
                            }
                        } else {
                            Button("Als erledigt markieren") {
                                plan = BasisPlan(s, "„\(a.titel)“ als erledigt markieren?", "erledigt", a.platz)
                            }
                        }
                        if s.kannZaehlen && s.konten.contains(where: { $0.lesen }) {
                            ForEach(s.konten.filter { $0.lesen }) { k in
                                Button("Probe mit \(k.titel)") {
                                    plan = BasisPlan(s, "Für „\(a.titel)“ die Einträge in \(k.titel) zählen und mit „\(s.anzeige)“ abschließen?", k.name, a.platz)
                                }
                            }
                        } else {
                            Text(s.kannZaehlen ? "Für einen Probelauf zuerst ein Testkonto verbinden." : "Probeläufe sind pausiert. Unter KI kannst du sie wieder erlauben.")
                                .font(KP.dm(13)).foregroundStyle(farbe.tinte2)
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

private struct ParkplatzAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.dismiss) private var schliessen
    @State private var entwurf: Parkentwurf
    @State private var fehler = ""

    init(entwurf: Parkentwurf) {
        _entwurf = State(initialValue: entwurf)
    }

    var body: some View {
        NavigationStack {
            Form {
                let stand = mappe.parkstand(entwurf, in: nova.aufgabenstand)
                if let aufgabe = stand, aufgabe.status == "fertig" {
                    Section {
                        Text(aufgabe.titel).font(KP.dm(17,fett: true))
                        Label("Erledigt", systemImage: "checkmark.circle")
                        if !aufgabe.ergebnis.isEmpty && aufgabe.ergebnis != "Erledigt" {
                            Text(aufgabe.ergebnis)
                        }
                    }
                } else if let aufgabe = stand, aufgabe.offen {
                    Section {
                        Text(aufgabe.titel).font(KP.dm(17,fett: true))
                    } footer: {
                        Text("Der Stand bleibt auf diesem iPhone. Es wird kein Auftrag gestartet.")
                    }
                    Section("Letzter Schritt") {
                        TextField("Bis wohin bist du gekommen?", text: $entwurf.notiz.schritt, axis: .vertical)
                    }
                    Section("Offene Frage") {
                        TextField("Was ist noch unklar?", text: $entwurf.notiz.frage, axis: .vertical)
                    }
                    Section {
                        Button("Stand speichern") {
                            if let aktuell = mappe.parkstand(entwurf, in: nova.aufgabenstand),
                               mappe.parken(entwurf, bei: aktuell) {
                                schliessen()
                            } else {
                                fehler = mappe.meldung
                            }
                        }
                        .disabled(!entwurf.speicherbar || nova.basisLaedt)
                        if !fehler.isEmpty { Text(fehler) }
                    } footer: {
                        if entwurf.bisher == nil {
                            Text("Nach dem Speichern findest du beides über „Weiter“ an dieser Aufgabe.")
                        }
                    }
                } else {
                    Text("Diese Aufgabe ist gerade nicht verfügbar. Bitte öffne deine Aufgaben erneut.")
                }
            }
            .navigationTitle(entwurf.aktion)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(entwurf.notiz != (entwurf.bisher ?? Parknotiz()))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(entwurf.notiz == (entwurf.bisher ?? Parknotiz()) ? "Schließen" : "Abbrechen") {
                        schliessen()
                    }
                }
            }
        }
    }
}

private struct LokaleAufgabenzeile: View {
    @EnvironmentObject private var nova: Nova
    let buch: Aufgabenbuch
    let eintrag: Eigenstand
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(eintrag.titel).font(KP.dm(17,fett: true))
            if !eintrag.termin.isEmpty { Text(eintrag.termin) }
            Label(buch.meldung(fuer: eintrag), systemImage: eintrag.status == "fertig" ? "checkmark.circle.fill" : "circle")
                .font(KP.dm(13))
            if buch.darfAbhaken(eintrag) {
                Button("Auf dem iPhone abhaken") { nova.lokalAbhaken(eintrag) }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
                    .accessibilityLabel(eintrag.titel + " abhaken")
            }
        }
    }
}

/// Der Umstellungshinweis in der lokalen Aufgabenansicht (nur nach Face ID auf diesem iPhone). Gewöhnliche Zeilen
/// derselben Liste: Sie rollen mit, nichts ist festgeheftet, keine Aufgabe wird verdeckt oder entfernt.
/// Nur lesen und „Verstanden“. Kein Abruf, kein Wiederholen, keine Nachricht an den Nova-Server.
struct LokalerUmstellungsAbschnitt: View {
    let hinweis: Umstellungshinweis
    @EnvironmentObject private var nova: Nova

    var body: some View {
        Section {
            Text(verbatim: hinweis.titel)
                .font(KP.dm(17,fett: true))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("umstellungshinweis-lokal")
            Text(verbatim: hinweis.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("umstellungshinweis-lokal-text")
            if !hinweis.fuss.isEmpty {
                Text(verbatim: hinweis.fuss)
                    .font(.footnote.monospaced())
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .verfallen(let kennung, _) = hinweis.anzeige {
                Button {
                    nova.umstellungVerstanden(kennung)
                } label: {
                    Text("Verstanden")
                        .font(KP.dm(17, fett: true))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("umstellung-verstanden")
                .accessibilityHint("Blendet den Hinweis dauerhaft aus. Es wird nichts gesendet.")
                if nova.meldung == Nova.umstellungNichtGespeichert {
                    Text(verbatim: Nova.umstellungNichtGespeichert).font(KP.dm(13))
                }
            }
        }
    }
}

struct LokaleAufgabenAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase
    @State private var eingabe = ""
    var body: some View {
        NavigationStack {
            List {
                if let hinweis = nova.umstellungOffen(vordergrund: phase == .active) {
                    LokalerUmstellungsAbschnitt(hinweis: hinweis)
                }
                // Runde 7: Auch ohne Nova-Server ist der Plan „Mein Tag“ erreichbar. Er liegt auf diesem iPhone.
                LokalerTagAbschnitt()
                Section("Nur auf diesem iPhone") {
                    Text(nova.lokalerSchritt)
                    Text("Der Stand auf dem Nova-Server kann abweichen.").font(KP.dm(13))
                    Button("Mit Face ID anmelden und abgleichen") { Task { await nova.lokalAnmelden() } }
                        .disabled(nova.basisLaedt)
                        .frame(minHeight: 44)
                    if let b = nova.buch {
                        ForEach(b.liste.filter { $0.status != "archiv" }) { a in
                            LokaleAufgabenzeile(buch: b, eintrag: a)
                        }
                        if b.offen { Text(b.hinweis) }
                    }
                }
                Section {
                    TextField("Aufgabe ändern", text: $eingabe)
                    Button("Lokal speichern") {
                        nova.chatEntwurf = eingabe
                        if nova.senden(eingabe, gesprochen: false) { eingabe = "" }
                    }
                    if !nova.lokaleAntwort.isEmpty { Text(nova.lokaleAntwort) }
                    Button("Sperren und zurück") { nova.sperren() }
                }
            }.navigationTitle("Meine Aufgaben")
        }
    }
}
