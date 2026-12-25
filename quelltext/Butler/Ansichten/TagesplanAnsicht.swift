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
                    Button { entwurf = Tagesaufgabe() } label: { Label("Aufgabe hinzufügen", systemImage: "plus.circle.fill") }.accessibilityIdentifier("plan-neu")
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
                        Button("Kurz zurückstellen") {
                            var neu = a
                            neu.kurzPausieren(jetzt: Date())
                            if mappe.speichern(neu) { weiter = mappe.plan.zuletzt }
                        }
                    }
                }
                if mappe.plan.punkte.isEmpty {
                    ContentUnavailableView("Platz für deinen Tag", systemImage: "checklist", description: Text("Beginne mit einer einzigen Aufgabe."))
                }
                let tag = Tagesauswahl(mappe.plan, jetzt: Date())
                gruppe("Eingang", tag.eingang)
                gruppe("Heute", tag.heute)
                gruppe("Später", tag.spaeter)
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

    private func details(_ a: Tagesaufgabe) -> String {
        var werte = [String]()
        if a.projekt != .offen { werte.append(a.projekt.rawValue) }
        if let datum = a.faellig { werte.append(datum.formatted(date: .abbreviated, time: .shortened)) }
        if let bis = a.ruheBis, bis > Date() { werte.append("Zurück ab " + Tageshilfe.zeit(bis)) }
        if a.wiederholung != .nie { werte.append(a.wiederholung.rawValue) }
        if !a.naechster.isEmpty { werte.append(a.naechster) }
        return werte.joined(separator: ", ")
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
                                    if a.projekt != .offen { Text(a.projekt.rawValue).font(KP.dm(14)).foregroundStyle(.secondary) }
                                    if let bis = a.ruheBis, bis > Date() { Text("Zurück ab " + Tageshilfe.zeit(bis)).font(KP.dm(14)) }
                                    if let datum = a.faellig { Text(datum, format: .dateTime.day().month().year().hour().minute()).font(KP.dm(15)) }
                                    if a.wiederholung != .nie { Label(a.wiederholung.rawValue, systemImage: "repeat").font(KP.dm(13)) }
                                    if !a.naechster.isEmpty { Text(a.naechster).font(KP.dm(15)) }
                                }
                                Spacer()
                                Image(systemName: "pencil").accessibilityHidden(true)
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityIdentifier(titel == "Eingang" ? "plan-eingang-eintrag" : "plan-eintrag")
                            .accessibilityLabel(Text(verbatim: a.titel))
                            .accessibilityValue(Text(verbatim: details(a)))
                            .accessibilityHint("Aufgabe ändern")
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
                                    Button("Hier weitermachen") { mappe.fokussieren(Fokuszeit(aufgabe: a.id)); weiter = mappe.plan.zuletzt; nurEinSchritt = false }
                                    Button("Mach mir das einfacher") { weiter = a; nurEinSchritt = true }
                                    Button("Kurz zurückstellen") {
                                        var neu = a
                                        neu.kurzPausieren(jetzt: Date())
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
