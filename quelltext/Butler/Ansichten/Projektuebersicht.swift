import SwiftUI

private extension Tagesprojekt {
    var symbol: String {
        switch self {
        case .jugendclub: "person.3"
        case .tauchen: "water.waves"
        case .privat: "heart"
        case .arbeit: "briefcase"
        case .offen: "tray"
        }
    }

    var kurz: String {
        switch self {
        case .jugendclub: "Feste, Bestellungen und Helfer"
        case .tauchen: "Website und Verwaltung"
        case .privat: "Eigene Projekte und Ideen"
        case .arbeit: "Bei Bedarf"
        case .offen: "Noch keinem Projekt zugeordnet"
        }
    }
}

struct Projektuebersicht: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var nova: Nova

    var body: some View {
        List {
            if mappe.bereit {
                let offen = mappe.plan.offen
                Section("Auf diesem iPhone") {
                    ForEach(Tagesprojekt.allCases) { projekt in
                        let liste = offen.filter { $0.projekt == projekt }
                        NavigationLink {
                            Projektliste(projekt: projekt)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(projekt.rawValue).font(KP.dm(18, fett: true))
                                        Spacer()
                                        if !liste.isEmpty {
                                            Text("\(liste.count) offen").font(KP.dm(14)).foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(verbatim: liste.first?.titel ?? projekt.kurz)
                                        .lineLimit(2).font(KP.dm(15)).foregroundStyle(.secondary)
                                }.padding(.vertical, 6)
                            } icon: { Image(systemName: projekt.symbol) }
                        }.accessibilityIdentifier("projekt-" + projekt.rawValue)
                    }
                }
            } else if nova.basis != nil {
                Button("Tagesplan erneut laden") { mappe.laden() }
            }
            if mappe.bereit, let basis = nova.basis, basis.eingeschraenkt != true {
                Section("Notion") {
                    if let ziel = NotionSeite.ziel(mappe.plan.notionSeite) {
                        Link(destination: ziel) { Label("Nova · Kompass öffnen", systemImage: "safari") }
                    }
                    NavigationLink { NotionLesezeichen() } label: {
                        Label(mappe.plan.notionSeite == nil ? "Kompass verknüpfen" : "Lesezeichen ändern",
                              systemImage: "bookmark")
                    }
                }
            }
            Section("Auf dem Mini-PC") {
                if let basis = nova.basis, basis.eingeschraenkt != true {
                    NavigationLink(value: MeineSeite.aufgaben) {
                        Label("Meine Aufgaben", systemImage: "checklist")
                    }
                }
                NavigationLink { ProjekteAnsicht() } label: {
                    Label("Woran Nova arbeitet", systemImage: "waveform.path.ecg")
                }
            }
        }
        .navigationTitle("Projekte")
        .scrollContentBackground(.hidden).background(TiefblauGrund())
    }
}

private struct Projektliste: View {
    let projekt: Tagesprojekt
    @EnvironmentObject private var mappe: Tagesmappe
    @State private var editor: Tagesaufgabe?
    @State private var suche = ""
    @State private var nurBestellungen = false

    private func passt(_ a: Tagesaufgabe) -> Bool {
        guard a.projekt == projekt, a.abgelegt != true else { return false }
        let posten = a.festposten.map { $0.fest + " " + $0.jahr + " " + $0.artikel } ?? ""
        let text = [a.titel, a.naechster, posten].joined(separator: " ").lowercased()
        if nurBestellungen && a.festposten == nil && !["bestell", "einkauf", "molton", "besorg", "getränke"].contains(where: text.contains) { return false }
        return suche.isEmpty || text.localizedStandardContains(suche)
    }

    var body: some View {
        List {
            let offen = mappe.plan.offen.filter(passt)
            let bisher = mappe.plan.punkte.filter { passt($0) && $0.erledigtAm != nil }
                .sorted { ($0.erledigtAm ?? .distantPast) > ($1.erledigtAm ?? .distantPast) }
            let pausiert = mappe.plan.punkte.filter { passt($0) && $0.pausiert && !$0.fertig }
            Section {
                Button {
                    editor = Tagesaufgabe(projektwahl: projekt)
                } label: { Label("Aufgabe hinzufügen", systemImage: "plus.circle.fill") }
                if projekt == .jugendclub {
                    Button {
                        editor = Tagesaufgabe(projektwahl: .jugendclub, festposten: Festposten())
                    } label: { Label("Bestellposten hinzufügen", systemImage: "cart.badge.plus") }
                    Toggle("Nur Bestellungen und Einkauf", isOn: $nurBestellungen)
                }
                if let zuletzt = mappe.schritt, zuletzt.danach.projekt == projekt {
                    Button("Letzte Änderung rückgängig") { mappe.rueckgaengig() }
                }
                if !mappe.meldung.isEmpty { Text(mappe.meldung) }
            }
            Section("Offen") {
                if offen.isEmpty {
                    Text(suche.isEmpty && !nurBestellungen ? "Hier ist gerade nichts offen." : "Keine passenden offenen Aufgaben.").foregroundStyle(.secondary)
                }
                ForEach(offen) { a in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { editor = a } label: { beschriftung(a) }.buttonStyle(.plain)
                        HStack(spacing: 18) {
                            Button(mappe.plan.fokus == a.id ? "Im Fokus" : "In den Fokus") {
                                mappe.fokussieren(Fokuszeit(aufgabe: a.id))
                            }.disabled(mappe.plan.fokus == a.id)
                            Button("Erledigt") {
                                var neu = a
                                neu.abschliessen(am: Date())
                                mappe.speichern(neu)
                            }
                        }.buttonStyle(.borderless).font(KP.dm(16, fett: true)).frame(minHeight: 44)
                    }
                }
            }
            if !pausiert.isEmpty {
                Section("Pausiert") {
                    ForEach(pausiert) { a in
                        Button { editor = a } label: { beschriftung(a) }.buttonStyle(.plain)
                    }
                }
            }
            if !bisher.isEmpty {
                Section("Zuletzt erledigt") {
                    ForEach(bisher) { a in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: a.titel).font(KP.dm(17, fett: true))
                            if !a.naechster.isEmpty { Text(verbatim: a.naechster) }
                            if let posten = a.festposten { details(posten) }
                            if let datum = a.erledigtAm {
                                Text(datum, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
                            }
                            Button("Als neue Aufgabe übernehmen") {
                                var vorlage = a.festposten
                                if let jahr = vorlage.flatMap({ Int($0.jahr) }), jahr < 9999 {
                                    vorlage?.jahr = String(jahr + 1)
                                }
                                editor = Tagesaufgabe(titel: a.titel, naechster: a.naechster, projektwahl: projekt, festposten: vorlage)
                            }.font(KP.dm(15, fett: true)).frame(minHeight: 44)
                        }
                    }
                }
            }
        }.font(KP.dm(16))
            .scrollContentBackground(.hidden).background(TiefblauGrund())
            .navigationTitle(projekt.rawValue)
            .searchable(text: $suche, prompt: "Aufgabe oder Fest suchen")
            .sheet(item: $editor) { a in Tageseditor(aufgabe: a) }
    }

    private func details(_ p: Festposten) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: p.fest + " " + p.jahr).font(KP.dm(14))
            Text(verbatim: p.artikel + " · " + p.menge + " " + p.einheit).font(KP.dm(16, fett: true))
            if let wert = p.wertVergleich(in: mappe.plan) {
                Text(verbatim: wert).font(KP.dm(14)).foregroundStyle(.secondary)
            }
        }
    }

    private func beschriftung(_ a: Tagesaufgabe) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: a.titel).font(KP.dm(18, fett: true))
            if let posten = a.festposten { details(posten) }
            if a.faellig != nil || a.ruheBis != nil {
                Text(Tageshilfe.hinweis(a, jetzt: Date())).font(KP.dm(14)).foregroundStyle(.secondary)
            }
            if !a.naechster.isEmpty { Text(verbatim: a.naechster).font(KP.dm(16)) }
        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
}


private struct NotionLesezeichen: View {
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.dismiss) private var schliessen
    @State private var eingabe = ""

    var body: some View {
        Form {
            Section {
                TextField("Notion-Seitenlink", text: $eingabe)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if let id = NotionSeite.kennung(aus: eingabe), let ziel = NotionSeite.ziel(id) {
                    Link("Seite in Notion ansehen", destination: ziel)
                    Button("Als Kompass speichern") {
                        if mappe.lesezeichen(id) { schliessen() }
                    }
                } else if !eingabe.isEmpty {
                    Text("Bitte kopiere den Seitenlink direkt aus Notion.")
                }
            } footer: {
                Text("Öffne „Nova · Kompass“ in Notion und wähle „Link kopieren“. Nova speichert nur die Seitenkennung in deiner Tagesmappe. Aufgaben werden nicht synchronisiert.")
            }
            if mappe.plan.notionSeite != nil {
                Button("Lesezeichen entfernen", role: .destructive) {
                    if mappe.lesezeichen(nil) { schliessen() }
                }
            }
            if !mappe.meldung.isEmpty { Text(mappe.meldung) }
        }
        .navigationTitle("Notion")
        .font(KP.dm())
    }
}
