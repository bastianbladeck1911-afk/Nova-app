import SwiftUI

struct EingangTinte {
    let schema: ColorScheme
    var grund: Color { schema == .dark ? KP.tief : KP.sand }
    var flaeche: Color { schema == .dark ? KP.wald : KP.creme }
    var tinte: Color { schema == .dark ? KP.creme : KP.wald }
    var leise: Color { tinte.opacity(0.76) }
    var kante: Color { tinte.opacity(0.16) }
    var akzent: Color { schema == .dark ? KP.gold : KP.rost }
}

struct KompassEingangAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.colorScheme) private var schema
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var schrift
    @State private var auswahl = KompassEingang.Auswahl.neu
    @State private var projekt: Tagesprojekt?
    @State private var suche = ""
    @FocusState private var schreibt: Bool
    @State private var bearbeiten: Tagesaufgabe?
    @State private var zuletztErledigt: Tagesaufgabe?
    private var farbe: EingangTinte { EingangTinte(schema: schema) }

    var body: some View {
        Group {
            if let basis = nova.basis, !basis.sitzung.isEmpty, basis.eingeschraenkt != true {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if phase == .active { suchfeld }
                        // Die Safari-Präsentation bleibt auch bei kurzen Systemabfragen montiert.
                        // Der bestehende Szenenschutz verdeckt den Inhalt.
                        KompassGeraeteKnopf()
                        if phase == .active {
                            MitAppleTerminen(automatisch: false) { quelle in
                                inhalt(quelle)
                            }
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 700)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    if phase == .active { rueckweg }
                }
            } else {
                ContentUnavailableView("Eingang gesperrt", systemImage: "lock")
            }
        }
        .background(farbe.grund.ignoresSafeArea())
        .font(KP.dm()).foregroundStyle(farbe.tinte).tint(farbe.tinte)
        .navigationTitle("Eingang")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(farbe.grund, for: .navigationBar)
        .sheet(item: $bearbeiten) { a in
            Tageseditor(aufgabe: a) { _ in
                // Der erste gespeicherte Gedanke kann schon eine Frist haben.
                if a.stand == 0 { auswahl = .alle }
            }.modifier(NovaTinte())
        }
    }

    private var suchfeld: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(farbe.leise).accessibilityHidden(true)
            TextField("Titel, Projekt oder Quelle", text: $suche)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("eingang-suche")
                .focused($schreibt).submitLabel(.search)
                .onSubmit { schreibt = false }
                .frame(minHeight: 48)
            if !suche.isEmpty {
                Button { suche = "" } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("Suche löschen")
            }
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(minHeight: 54)
        .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(schreibt ? farbe.tinte : farbe.kante, lineWidth: schreibt ? 1.5 : 1)
                .allowsHitTesting(false)
        }
    }

    private func inhalt(_ quelle: AppleUebersicht) -> some View {
        let liste = KompassEingang(plan: mappe.bereit ? mappe.plan : Tagesplan(),
                                    apple: quelle.tag, server: nova.aufgabenstand?.aufgaben ?? [],
                                    jetzt: Date())
        let sucht = !suche.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // Ein Suchbegriff durchsucht alle sichtbaren Quellen. Beim Löschen kehren
        // die bisherigen Filter zurück. Nur „Mein Tag“ hat eine Projektzuordnung.
        let treffer = liste.sichtbar(sucht ? .alle : auswahl, suche: suche).filter { zeile in
            guard !sucht, let projekt else { return true }
            guard case .plan(let aufgabe) = zeile.ziel else { return false }
            return aufgabe.projekt == projekt
        }
        return LazyVStack(alignment: .leading, spacing: 10) {
            if sucht {
                Text("Auf diesem Gerät · \(treffer.count) Treffer")
                    .font(KP.dm(15, fett: true)).accessibilityAddTraits(.isHeader)
            } else {
                zeitraum
                filter
            }
            quellen(quelle)
            if treffer.isEmpty && !quelle.laedt {
                leer(sucht: sucht, weitere: !liste.sichtbar(.alle).isEmpty)
            }
            ForEach(treffer) { z in karte(z) }
            Text("„Mein Tag“ bleibt auf diesem Gerät. Die Suche umfasst alle hier verfügbaren Quellen, unabhängig von den Filtern. Termine und Erinnerungen kannst du in den Apple-Apps ändern.")
                .font(KP.dm(14)).foregroundStyle(farbe.leise).padding(.vertical, 12)
        }
    }

    @ViewBuilder private var zeitraum: some View {
        let werte: [KompassEingang.Auswahl] = [.neu, .heute, .offen, .alle]
        if schrift >= .xxLarge {
            Picker("Anzeige", selection: $auswahl) {
                ForEach(werte, id: \.self) { wert in Text(wert.rawValue).tag(wert) }
            }
            .pickerStyle(.menu).frame(minHeight: 44)
        } else {
            HStack(spacing: 2) {
                ForEach(werte, id: \.self) { wert in
                    let aktiv = wert == auswahl
                    Button { auswahl = wert } label: {
                        Text(wert.rawValue)
                            .font(KP.dm(15, fett: true))
                            .foregroundStyle(aktiv ? farbe.grund : farbe.leise)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(aktiv ? farbe.tinte : Color.clear, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(aktiv ? .isSelected : [])
                }
            }
            .padding(3).background(farbe.tinte.opacity(0.065), in: Capsule())
        }
    }

    private var filter: some View {
        let anordnung = schrift >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return anordnung {
            Text(erklaerung).font(KP.dm(14)).foregroundStyle(farbe.leise)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Picker("Projekt in Mein Tag", selection: $projekt) {
                    Text("Alle Quellen").tag(nil as Tagesprojekt?)
                    ForEach(Tagesprojekt.allCases) { p in
                        Text(p.rawValue).tag(Optional(p))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: projekt == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    Text(projekt?.rawValue ?? "Projekt")
                }
                .font(KP.dm(15, fett: true))
                .foregroundStyle(projekt == nil ? farbe.tinte : farbe.akzent)
                .frame(minHeight: 44)
            }.accessibilityHint("Filtert die Aufgaben aus Mein Tag.")
        }
    }

    private var erklaerung: String {
        if projekt != nil { return "Nur aus „Mein Tag“" }
        switch auswahl {
        case .heute: return "Heute, im Fokus oder überfällig"
        case .neu: return "Ungeplante Gedanken und Erinnerungen ohne Datum"
        case .offen: return "Offene Aufgaben und Erinnerungen"
        case .alle: return "Alle offenen Einträge und Termine der nächsten sieben Tage"
        }
    }

    private func leer(sucht: Bool, weitere: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: sucht ? "magnifyingglass" : "tray")
                .font(.title2).foregroundStyle(farbe.akzent).accessibilityHidden(true)
            Text(sucht ? "Kein Treffer" : "Hier ist gerade nichts offen.")
                .font(KP.titel(25)).multilineTextAlignment(.center)
            if sucht {
                Text("Versuch es mit einem kürzeren Wort.")
                    .font(KP.dm(15)).foregroundStyle(farbe.leise)
            } else if weitere || projekt != nil {
                Button("Alle anzeigen") {
                    projekt = nil
                    auswahl = .alle
                }
                .font(KP.dm(16, fett: true)).frame(minHeight: 44)
            } else if mappe.bereit {
                Button {
                    bearbeiten = Tagesaufgabe()
                } label: {
                    Label("Gedanken festhalten", systemImage: "plus")
                        .font(KP.dm(16, fett: true)).frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 22)
    }

    @ViewBuilder private var rueckweg: some View {
        if let zuletztErledigt, mappe.schritt?.danach == zuletztErledigt {
            Button {
                mappe.rueckgaengig()
                self.zuletztErledigt = nil
            } label: {
                Label("Abgehakt · Rückgängig", systemImage: "arrow.uturn.backward")
                    .font(KP.dm(15, fett: true)).foregroundStyle(farbe.grund)
                    .padding(.horizontal, 22).frame(minHeight: 48)
                    .background(farbe.tinte, in: Capsule())
            }
            .accessibilityHint(zuletztErledigt.titel)
            .padding(.bottom, 8)
        }
    }

    private func quellen(_ quelle: AppleUebersicht) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !mappe.bereit {
                Button("Mein Tag ist nicht verfügbar · Erneut öffnen") { mappe.laden() }
                    .frame(minHeight: 44).foregroundStyle(farbe.akzent)
            }
            if !mappe.meldung.isEmpty { Text(mappe.meldung).foregroundStyle(farbe.akzent) }
            if quelle.laedt {
                ProgressView("Kalender und Erinnerungen werden geladen …")
            } else if let hinweis = quelle.hinweis {
                NavigationLink(value: AppleZiel.auswahl) {
                    Label(hinweis, systemImage: "calendar.badge.exclamationmark").frame(minHeight: 44)
                }
            } else if !quelle.erlaubt {
                Text("Kalender und Erinnerungen sind nicht verfügbar.")
            }
            if let buch = nova.buch, buch.offen {
                NavigationLink(value: MeineSeite.aufgaben) {
                    Label(buch.hinweis + " Aufgaben prüfen", systemImage: "arrow.triangle.2.circlepath")
                        .frame(minHeight: 44)
                }
            } else if nova.aufgabenstand == nil {
                NavigationLink(value: MeineSeite.aufgaben) {
                    Label("Nova-Aufgaben nicht bestätigt · Prüfen", systemImage: "exclamationmark.circle")
                        .frame(minHeight: 44)
                }
            }
        }
        .font(KP.dm(14, fett: true)).foregroundStyle(farbe.leise)
        .multilineTextAlignment(.leading)
    }

    private func karte(_ z: KompassEingang.Zeile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            switch z.ziel {
            case .plan(let a):
                HStack(spacing: 8) {
                    if a.quelle == nil {
                        Button {
                            var neu = a
                            neu.abschliessen(am: Date())
                            if neu != a, mappe.speichern(neu) {
                                zuletztErledigt = mappe.schritt?.danach
                            }
                        } label: {
                            Image(systemName: "circle").font(.title2)
                                .foregroundStyle(farbe.leise).frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Abhaken in Mein Tag · " + a.titel)
                    }
                    Button { bearbeiten = a } label: { zeile(z, symbol: a.quelle != nil) }
                        .accessibilityHint("Öffnet den Eintrag in Mein Tag.")
                }
                if z.verknuepft {
                    NavigationLink("Auch in Nova · separat bearbeiten", value: MeineSeite.aufgaben)
                        .font(KP.dm(14, fett: true)).frame(minHeight: 44)
                        .padding(.leading, 10)
                }
            case .apple:
                zeile(z)
            case .server:
                NavigationLink(value: MeineSeite.aufgaben) { zeile(z) }
                    .accessibilityHint("Öffnet die Nova-Aufgaben.")
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 8).padding(.trailing, 16).padding(.vertical, 12)
        .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).stroke(farbe.kante).allowsHitTesting(false)
        }
    }

    private func zeile(_ z: KompassEingang.Zeile, symbol: Bool = true) -> some View {
        HStack(spacing: 8) {
            if symbol {
                Image(systemName: z.symbol).foregroundStyle(farbe.leise).frame(width: 44)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: z.titel).font(KP.dm(17, fett: true))
                Text(verbatim: z.quelle + " · " + z.detail)
                    .font(KP.dm(14)).foregroundStyle(farbe.leise)
            }.frame(maxWidth: .infinity, alignment: .leading)
            switch z.ziel {
            case .apple: EmptyView()
            default:
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(farbe.leise)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(farbe.tinte).frame(minHeight: 48)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
