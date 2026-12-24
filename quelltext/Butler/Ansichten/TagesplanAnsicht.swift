import SwiftUI

struct TagesplanAnsicht: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @State private var entwurf: Tagesaufgabe?
    @State private var weiter: Tagesaufgabe?
    @State private var nurEinSchritt = false

    var body: some View {
        List {
            if !mappe.bereit {
                Section { Button("Erneut öffnen") { mappe.laden() } }
            } else {
                Section {
                    Button { entwurf = Tagesaufgabe() } label: { Label("Aufgabe hinzufügen", systemImage: "plus.circle.fill") }
                    Button {
                        nurEinSchritt = false
                        weiter = mappe.plan.zuletzt
                    } label: { Label("Wo war ich gerade?", systemImage: "bookmark") }
                        .disabled(mappe.plan.zuletzt == nil)
                    Button {
                        nurEinSchritt = true
                        weiter = mappe.plan.zuletzt
                    } label: { Label("Mach mir das einfacher", systemImage: "figure.walk") }
                        .disabled(mappe.plan.zuletzt == nil)
                } footer: {
                    Text("Wische eine Aufgabe zum Archivieren nach links. Dieser Plan gehört zur aktuellen Verbindung auf deinem iPhone. Deine Aufgaben auf dem Nova-Server bleiben separat erhalten.")
                }
                if let letzter = mappe.schritt {
                    Section {
                        Button {
                            mappe.rueckgaengig()
                            weiter = nil
                        } label: {
                            Label("Rückgängig · " + letzter.danach.titel, systemImage: "arrow.uturn.backward")
                        }
                    }
                }
                if let a = weiter, mappe.plan.punkte.contains(where: { $0 == a }) {
                    Section(nurEinSchritt ? "Nur ein kleiner Schritt" : "Hier warst du") {
                        Text(a.titel).font(KP.dm(17,fett: true))
                        Text(a.winzig)
                        if let tag = a.faellig { Text(tag, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary) }
                        Button("Nächsten Schritt festhalten") { entwurf = a }
                        Button("15 Minuten später") {
                            var neu = a
                            neu.spaeter(jetzt: Date())
                            if mappe.speichern(neu) { weiter = mappe.plan.zuletzt }
                        }
                    }
                }
                if mappe.plan.punkte.isEmpty {
                    ContentUnavailableView("Platz für deinen Tag", systemImage: "checklist", description: Text("Beginne mit einer einzigen Aufgabe."))
                }
                gruppe("Offen", mappe.plan.offen)
                gruppe("Pausiert", mappe.plan.punkte.filter { $0.pausiert && !$0.fertig && $0.abgelegt != true })
                gruppe("Erledigt", mappe.plan.punkte.filter { $0.fertig && $0.abgelegt != true })
                let archiv = mappe.plan.punkte.filter { $0.abgelegt == true }
                if !archiv.isEmpty {
                    Section("Archiv") {
                        ForEach(archiv) { a in
                            Button {
                                var neu = a
                                neu.abgelegt = false
                                mappe.speichern(neu)
                            } label: { Label("Zurückholen · " + a.titel, systemImage: "arrow.uturn.backward") }
                        }
                    }
                }
            }
            if !mappe.meldung.isEmpty { Text(mappe.meldung) }
        }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .font(KP.dm())
        .navigationTitle("Mein Tag")
        .sheet(item: $entwurf) { a in Tageseditor(aufgabe: a) }
    }

    @ViewBuilder private func gruppe(_ titel: String, _ liste: [Tagesaufgabe]) -> some View {
        if !liste.isEmpty {
            Section(titel) {
                ForEach(liste) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { entwurf = a } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(a.titel).font(KP.dm(17,fett: true))
                                    if let datum = a.faellig { Text(datum, format: .dateTime.day().month().year().hour().minute()).font(KP.dm(15)) }
                                    if a.wiederholung != .nie { Label(a.wiederholung.rawValue, systemImage: "repeat").font(KP.dm(13)) }
                                    if !a.naechster.isEmpty { Text(a.naechster).font(KP.dm(15)) }
                                }
                                Spacer()
                                Image(systemName: "pencil").accessibilityLabel("Ändern")
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                        HStack {
                            if a.aktiv {
                                Button("Erledigt") { var neu = a; neu.abschliessen(am: Date()); mappe.speichern(neu) }
                                Button(a.wiederholung == .werktags ? "Nächster Werktag" : "Morgen") {
                                    var neu = a
                                    neu.naechsterTag(jetzt: Date(), werktag: a.wiederholung == .werktags)
                                    mappe.speichern(neu)
                                }
                            }
                            Button(a.fertig ? "Wieder öffnen" : a.pausiert ? "Weiter" : "Pause") {
                                var neu = a
                                neu.pausiert = a.aktiv
                                neu.fertig = false
                                neu.erledigtAm = nil
                                mappe.speichern(neu)
                            }
                            if a.aktiv {
                                Menu {
                                    Button("Hier weitermachen") { mappe.speichern(a); weiter = mappe.plan.zuletzt; nurEinSchritt = false }
                                    Button("Mach mir das einfacher") { weiter = a; nurEinSchritt = true }
                                    Button("15 Minuten später") {
                                        var neu = a
                                        neu.spaeter(jetzt: Date())
                                        mappe.speichern(neu)
                                    }
                                    Button("Nächster Werktag") {
                                        var neu = a
                                        neu.naechsterTag(jetzt: Date(), werktag: true)
                                        mappe.speichern(neu)
                                    }
                                    Button("Tag und Uhrzeit ändern") { entwurf = a }
                                } label: {
                                    Image(systemName: "ellipsis.circle").frame(minWidth: 32, minHeight: 44)
                                }.accessibilityLabel("Weitere Möglichkeiten")
                            }
                        }.font(KP.dm(15)).buttonStyle(.borderless).frame(minHeight: 44)
                    }
                    .swipeActions {
                        Button("Archivieren") {
                            var neu = a
                            neu.abgelegt = true
                            mappe.speichern(neu)
                        }.tint(.indigo)
                    }
                }
            }
        }
    }
}

struct Tageseditor: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.dismiss) private var schliessen
    @State private var a: Tagesaufgabe
    init(aufgabe: Tagesaufgabe) { _a = State(initialValue: aufgabe) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Was steht an?") {
                    TextField("Aufgabe", text: $a.titel, axis: .vertical)
                    TextField("Was ist der nächste kleine Schritt?", text: $a.naechster, axis: .vertical)
                    if a.titel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Gib der Aufgabe einen kurzen Namen.").font(KP.dm(13))
                    }
                    if a.titel.count > 160 || a.naechster.count > 240 {
                        Text("Bitte kürze die Aufgabe auf 160 und den Schritt auf 240 Zeichen.")
                    }
                }
                Section("Zeitpunkt") {
                    Toggle("Fällig am", isOn: Binding(get: { a.faellig != nil }, set: { an in
                        a.faellig = an ? Date() : nil
                        a.anker = a.faellig
                        if !an { a.wiederholung = .nie }
                    }))
                    if a.faellig != nil {
                        DatePicker("Verschieben auf", selection: Binding(get: { a.faellig ?? Date() }, set: { a.verschieben(auf: $0) }))
                        Picker("Wiederholen", selection: $a.wiederholung) {
                            ForEach(Wiederholung.allCases) { Text($0.rawValue).tag($0) }
                        }.onChange(of: a.wiederholung) { _, _ in a.anker = a.faellig }
                        if a.wiederholung != .nie { Text("Nach dem Abhaken erscheint der nächste Termin.").font(KP.dm(13)) }
                    }
                    if !a.fertig { Toggle("Pausieren", isOn: $a.pausiert) }
                }
                if !mappe.meldung.isEmpty { Text(mappe.meldung) }
            }
            .scrollContentBackground(.hidden)
            .background(TiefblauGrund())
            .font(KP.dm())
            .navigationTitle(a.stand == 0 ? "Neue Aufgabe" : "Aufgabe ändern")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { if mappe.speichern(a) { schliessen() } }.disabled(!a.gueltig || !mappe.bereit)
                }
            }
        }
    }
}