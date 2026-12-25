import SwiftUI

struct Tageseditor: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.dismiss) private var schliessen
    @Environment(\.scenePhase) private var phase
    @State private var a: Tagesaufgabe
    @State private var jetzt = false
    @State private var sichtbar = false
    @State private var fehlt = false
    @State private var fragt = false
    @StateObject private var erlaubnisse = Erlaubnisse()
    @StateObject private var diktat = Zuhoerer()
    @FocusState private var schreibt: Bool
    private let gespeichert: ((Tagesaufgabe) -> Void)?

    init(aufgabe: Tagesaufgabe, gespeichert: ((Tagesaufgabe) -> Void)? = nil) {
        _a = State(initialValue: aufgabe)
        self.gespeichert = gespeichert
    }

    var body: some View {
        NavigationStack {
            Form {
                eingabe
                if a.projekt == .jugendclub || a.festposten != nil { bestellung }
                planung
                if !mappe.meldung.isEmpty { Text(mappe.meldung) }
            }
            .scrollContentBackground(.hidden)
            .background(TiefblauGrund())
            .font(KP.dm())
            .navigationTitle(a.stand == 0 ? "Festhalten" : "Aufgabe ändern")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(!a.titel.isEmpty || !a.naechster.isEmpty || a.festposten != nil)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        let eintrag = vorbereitet
                        if mappe.speichern(eintrag, jetztBeginnen: jetzt) {
                            gespeichert?(eintrag)
                            schliessen()
                        }
                    }.disabled(!vorbereitet.gueltig || !mappe.bereit || diktat.hoert || diktat.wartet || fragt)
                        .accessibilityIdentifier("aufgabe-speichern")
                }
            }
        }
        .onAppear { sichtbar = true; schreibt = a.titel.isEmpty && a.festposten == nil }
        .onDisappear { sichtbar = false; diktat.abbrechen() }
        .onChange(of: phase) { _, neu in if neu != .active { diktat.abbrechen() } }
    }

    private var eingabe: some View {
        Section {
            TextField(a.festposten == nil ? "Gedanke festhalten …" : "Eigener Titel (optional)", text: $a.titel, axis: .vertical)
                .lineLimit(1...5).frame(minHeight: 44)
                .autocorrectionDisabled(true)
                .focused($schreibt)
                .accessibilityIdentifier("aufgabe-titel")
                .disabled(diktat.hoert || diktat.wartet)
            Button {
                schreibt = false
                if diktat.hoert { diktat.beenden() }
                else { Task { await aufnehmen() } }
            } label: {
                Label(diktat.hoert ? "Fertig gesprochen" : "Diktieren", systemImage: diktat.hoert ? "stop.circle" : "mic")
            }.disabled(diktat.wartet || fragt)
            if let text = diktat.meldung { Text(text).font(KP.dm(14)) }
            if fehlt { Text("Erlaube Mikrofon und Spracherkennung in den iPhone-Einstellungen.").font(KP.dm(14)) }
            if a.titel.count > 160 || a.naechster.count > 240 {
                Text("Bitte kürze die Aufgabe auf 160 und den Schritt auf 240 Zeichen.").foregroundStyle(.red)
            }
            if a.faellig == nil, !diktat.hoert, let datum = Tageshilfe.vorschlag(a.titel, jetzt: Date()) {
                Button {
                    a.verschieben(auf: datum)
                } label: {
                    Label("Einplanen · " + datum.formatted(.dateTime.day().month().hour().minute().locale(Locale(identifier: "de_DE"))), systemImage: "calendar.badge.plus")
                }
            }
            Picker("Projekt", selection: $a.projektwahl) {
                Text("Automatisch · " + Tagesprojekt.vorschlag(a.titel).rawValue).tag(nil as Tagesprojekt?)
                ForEach(Tagesprojekt.allCases) { p in Text(p.rawValue).tag(Optional(p)) }
            }.disabled(a.festposten != nil)
        } header: {
            Text("Dein Gedanke")
        } footer: {
            if a.stand == 0 && a.quelle != nil {
                if let original = a.quelltermin {
                    Text("Angabe aus Nova · " + original + ". Prüfe die Uhrzeit vor dem Speichern. Bei einem Datum ohne Uhrzeit schlage ich 09:00 Uhr vor.")
                }
                Text("Dieser Eintrag bleibt auf dem iPhone. Die ursprüngliche Aufgabe auf dem Mini-PC bleibt separat bestehen.")
            } else if a.faellig == nil && !istHeute && !jetzt && !a.pausiert && !a.fertig && a.id != mappe.plan.fokus {
                Text("Ohne Frist bleibt der Gedanke im Eingang. Du kannst ihn später einplanen.")
            }
        }
    }

    private var vorbereitet: Tagesaufgabe {
        var eintrag = a
        if let posten = a.festposten, a.titel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            eintrag.titel = posten.artikel + " bestellen"
        }
        return eintrag
    }

    private var bestellung: some View {
        Section {
            if let posten = Binding($a.festposten) {
                TextField("Fest", text: posten.fest)
                TextField("Jahr", text: posten.jahr).keyboardType(.numberPad)
                TextField("Artikel", text: posten.artikel)
                TextField("Einheit, z. B. Kisten", text: posten.einheit)
                TextField("Menge", text: posten.menge).keyboardType(.decimalPad)
                if let vergleich = posten.wrappedValue.wertVergleich(in: mappe.plan, ohne: a.id) {
                    Label(vergleich, systemImage: "chart.bar").font(KP.dm(15, fett: true))
                }
                if !posten.wrappedValue.gueltig {
                    Text("Gib Fest, vierstelliges Jahr, Artikel und Einheit an. Die Menge muss größer als null sein, mit höchstens zwei Nachkommastellen.").font(KP.dm(14))
                }
                Button("Bestelldetails entfernen", role: .destructive) { a.festposten = nil }
            } else {
                Button {
                    a.projektwahl = .jugendclub
                    a.festposten = Festposten()
                    schreibt = false
                } label: { Label("Bestellmenge vergleichen", systemImage: "cart.badge.plus") }
            }
        } header: {
            Text("Bestellliste")
        } footer: {
            if a.festposten != nil {
                Text("Nova vergleicht erledigte Bestellungen mit gleichem Fest, Artikel und gleicher Einheit auf diesem iPhone. Es wird keine Bestellung versendet.")
            }
        }
    }

    private var istHeute: Bool {
        a.geplantAm.map { Calendar.current.isDateInToday($0) } ?? false
    }

    private var planung: some View {
        Section("Optional") {
            if a.aktiv && a.faellig == nil && mappe.plan.fokus != a.id && !jetzt {
                Toggle("Für heute einplanen", isOn: Binding(get: { istHeute }, set: { an in
                    a.geplantAm = an ? Date() : nil
                    a.ruheBis = nil
                }))
                if istHeute {
                    Text("Ohne feste Uhrzeit. Was offen bleibt, findest du morgen im Eingang.").font(KP.dm(14))
                }
            }
            if a.aktiv && mappe.plan.fokus != a.id {
                Toggle("Jetzt in den Fokus nehmen", isOn: $jetzt).accessibilityIdentifier("aufgabe-fokus")
                if jetzt && mappe.plan.uhr != nil {
                    Text("Die laufende Fokuszeit wird beendet. Die bisherige Aufgabe bleibt erhalten.").font(KP.dm(14))
                }
            }
            TextField("Nächster kleiner Schritt", text: $a.naechster, axis: .vertical)
            Toggle("Fällig am", isOn: Binding(get: { a.faellig != nil }, set: { an in
                a.faellig = an ? Date().addingTimeInterval(3600) : nil
                a.anker = a.faellig
                a.ruheBis = nil
                if !an { a.wiederholung = .nie }
            }))
            if a.faellig != nil {
                DatePicker("Frist", selection: Binding(get: { a.faellig ?? Date() }, set: { a.verschieben(auf: $0) }))
                Picker("Wiederholen", selection: $a.wiederholung) {
                    ForEach(Wiederholung.allCases) { Text($0.rawValue).tag($0) }
                }.onChange(of: a.wiederholung) { _, _ in a.anker = a.faellig }
                if a.wiederholung != .nie { Text("Nach dem Abhaken erscheint der nächste Termin.").font(KP.dm(13)) }
            }
            if !a.fertig, a.stand > 0 { Toggle("Pausieren", isOn: $a.pausiert) }
        }
    }

    @MainActor private func aufnehmen() async {
        guard !fragt else { return }
        fragt = true
        defer { fragt = false }
        erlaubnisse.auffrischen()
        let noetig: [ErlaubnisArt] = [.mikrofon, .sprache]
        for art in noetig where erlaubnisse.stand(art) == .offen {
            guard sichtbar else { return }
            await erlaubnisse.fragen(art)
        }
        fehlt = noetig.contains { erlaubnisse.stand($0) != .erlaubt }
        guard !fehlt, sichtbar, phase == .active, !diktat.hoert, !diktat.wartet else { return }
        let davor = a.titel
        diktat.starten { wert in
            if !wert.isEmpty { a.titel = Diktat.zusammen(vorher: davor, gesprochen: wert) }
        }
    }
}

struct KleinerSchritt: View {
    let aufgabe: Tagesaufgabe
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Nur dieser eine Schritt.").font(KP.titel(35)).accessibilityAddTraits(.isHeader)
                Text(verbatim: aufgabe.winzig).font(KP.dm(21, fett: true))
                Text(verbatim: aufgabe.titel).font(KP.dm(15))
                if let datum = aufgabe.faellig { Text(datum, format: .dateTime.day().month().hour().minute()) }
                Button {
                    var uhr = Fokuszeit(aufgabe: aufgabe.id, minuten: 2)
                    uhr.umschalten(Date())
                    mappe.fokussieren(uhr)
                    if mappe.plan.uhr == uhr { schliessen() }
                } label: {
                    Label("2 Minuten starten", systemImage: "play.fill")
                        .padding(.horizontal, 22).frame(minHeight: 50)
                        .foregroundStyle(KP.creme).background(KP.wald, in: Capsule())
                }
                if !mappe.meldung.isEmpty { Text(mappe.meldung) }
                Button("Zurück") { schliessen() }.frame(minHeight: 44)
            }.padding(26).frame(maxWidth: 560, alignment: .leading)
        }.frame(maxWidth: .infinity).font(KP.dm(16, fett: true)).foregroundStyle(KP.wald)
            .background(KP.creme.ignoresSafeArea()).buttonStyle(.plain)
    }
}
