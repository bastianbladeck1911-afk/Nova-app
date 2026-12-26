import SwiftUI

struct KompassEingangAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.colorScheme) private var schema
    @Environment(\.scenePhase) private var phase
    @State private var auswahl = KompassEingang.Auswahl.heute
    @State private var suche = ""
    @State private var bearbeiten: Tagesaufgabe?
    @State private var zuletztErledigt: Tagesaufgabe?
    private var farbe: Tiefblau { Tiefblau.fuer(schema) }

    var body: some View {
        Group {
            if let basis = nova.basis, !basis.sitzung.isEmpty, basis.eingeschraenkt != true {
                VStack(spacing: 0) {
                    // Bleibt auch bei einer kurzen Systemabfrage von Safari
                    // montiert. Der bestehende Szenenschutz verdeckt den Inhalt.
                    KompassGeraeteKnopf().padding(.horizontal, 18).padding(.top, 8)
                        .frame(maxWidth: 700)
                    if phase == .active {
                        MitAppleTerminen(automatisch: false) { quelle in
                            inhalt(quelle)
                        }
                    } else {
                        Spacer()
                    }
                }
            } else {
                ContentUnavailableView("Eingang gesperrt", systemImage: "lock")
            }
        }
        .background(TiefblauGrund())
        .font(KP.dm())
        .navigationTitle("Eingang")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $bearbeiten) { a in
            Tageseditor(aufgabe: a).modifier(NovaTinte())
        }
    }

    private func inhalt(_ quelle: AppleUebersicht) -> some View {
        let liste = KompassEingang(plan: mappe.bereit ? mappe.plan : Tagesplan(),
                                    apple: quelle.tag, server: nova.aufgabenstand?.aufgaben ?? [],
                                    jetzt: Date())
        let sucht = !suche.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let treffer = liste.sichtbar(sucht ? .alle : auswahl, suche: suche)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                suchfeld
                if sucht {
                    Text("Auf diesem Gerät · \(treffer.count) Treffer").font(KP.dm(15, fett: true))
                } else {
                    Picker("Anzeige", selection: $auswahl) {
                        ForEach(KompassEingang.Auswahl.allCases, id: \.self) { wert in
                            Text(wert.rawValue).tag(wert)
                        }
                    }.pickerStyle(.segmented)
                    Text(erklaerung).font(KP.dm(14)).foregroundStyle(farbe.tinte2)
                }
                quellen(quelle)
                if treffer.isEmpty && !quelle.laedt {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(sucht ? "Kein Treffer" : "Hier ist gerade kein Eintrag sichtbar.")
                            .font(KP.titel(24))
                        if !sucht && auswahl != .alle {
                            Button("Alle anzeigen") { auswahl = .alle }.frame(minHeight: 44)
                        }
                    }.padding(.vertical, 16)
                }
                ForEach(treffer) { z in
                    karte(z)
                }
                Text("„Mein Tag“ bleibt auf diesem Gerät. Die Suche nutzt die hier sichtbaren Quellen. Kalendereinträge und Erinnerungen kannst du in den Apple-Apps ändern.")
                    .font(KP.dm(14)).foregroundStyle(farbe.tinte2).padding(.top, 6)
            }
            .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if let zuletztErledigt, mappe.schritt?.danach == zuletztErledigt {
                Button {
                    mappe.rueckgaengig()
                    self.zuletztErledigt = nil
                } label: {
                    Label("Abgehakt · Rückgängig", systemImage: "arrow.uturn.backward")
                        .font(KP.dm(15, fett: true)).foregroundStyle(farbe.aufAktion)
                        .padding(.horizontal, 22).frame(minHeight: 48)
                        .background(farbe.aktion, in: Capsule())
                }
                .accessibilityHint(zuletztErledigt.titel)
                .padding(.bottom, 8)
            }
        }
    }

    private var suchfeld: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(farbe.tinte2)
            TextField("Titel, Projekt oder Quelle", text: $suche)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("eingang-suche")
            if !suche.isEmpty {
                Button { suche = "" } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("Suche löschen")
            }
        }
        .padding(.horizontal, 14).frame(minHeight: 52)
        .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(farbe.kante).allowsHitTesting(false))
    }

    private var erklaerung: String {
        switch auswahl {
        case .heute: return "Heute, im Fokus und überfällig"
        case .neu: return "Ungeplante Gedanken und Erinnerungen ohne Datum"
        case .offen: return "Offene Aufgaben und Erinnerungen"
        case .alle: return "Alle offenen Einträge und Termine der nächsten sieben Tage"
        }
    }

    @ViewBuilder private func quellen(_ quelle: AppleUebersicht) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !mappe.bereit {
                Button("Mein Tag ist nicht verfügbar · Erneut öffnen") { mappe.laden() }
                    .frame(minHeight: 44)
            }
            if !mappe.meldung.isEmpty { Text(mappe.meldung) }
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
        }.font(KP.dm(14, fett: true)).foregroundStyle(farbe.akzent)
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
                            Image(systemName: "checkmark.circle").font(.title2)
                                .foregroundStyle(farbe.akzent).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Abhaken in Mein Tag · " + a.titel)
                    }
                    Button { bearbeiten = a } label: { zeile(z, symbol: a.quelle != nil) }
                        .accessibilityHint("Öffnet den Eintrag in Mein Tag.")
                }
                if z.verknuepft {
                    NavigationLink("Auch in Nova · separat bearbeiten", value: MeineSeite.aufgaben)
                        .font(KP.dm(14, fett: true)).frame(minHeight: 44)
                }
            case .apple:
                zeile(z)
            case .server:
                NavigationLink(value: MeineSeite.aufgaben) { zeile(z) }
                    .accessibilityHint("Öffnet die Nova-Aufgaben.")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(farbe.flaeche, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(farbe.kante).allowsHitTesting(false))
    }

    private func zeile(_ z: KompassEingang.Zeile, symbol: Bool = true) -> some View {
        HStack(spacing: 12) {
            if symbol { Image(systemName: z.symbol).foregroundStyle(farbe.akzent).frame(width: 22) }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: z.titel).font(KP.dm(17, fett: true))
                Text(verbatim: z.quelle + " · " + z.detail)
                    .font(KP.dm(14)).foregroundStyle(farbe.tinte2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            switch z.ziel {
            case .apple: EmptyView()
            default: Image(systemName: "chevron.right").font(.caption).foregroundStyle(farbe.tinte2)
            }
        }
        .foregroundStyle(farbe.tinte).frame(minHeight: 48)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
