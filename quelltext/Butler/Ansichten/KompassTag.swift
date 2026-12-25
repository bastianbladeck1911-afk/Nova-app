import SwiftUI

enum Tagesfilter: String, CaseIterable {
    case heute = "Heute", eingang = "Eingang", spaeter = "Später", gedanken = "Gedanken", erledigt = "Erledigt"
}

struct Fokuskarte: View {
    @Binding var editor: Tagesaufgabe?
    @Binding var gespeichert: UUID?
    @State private var klein: Tagesaufgabe?
    @State private var letzteAktion: UUID?
    let sichtbar: Bool
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let auswahl = Tagesauswahl(mappe.plan, jetzt: zeit.date)
            let stand = Startblatt.aus(nova, planLesbar: mappe.bereit, plan: mappe.plan, jetzt: zeit.date)
            VStack(alignment: .leading, spacing: 6) {
                if let hinweis = nova.umstellungOffen(vordergrund: phase == .active) {
                    UmstellungsKarte(hinweis: hinweis)
                        .environment(\.colorScheme, .light)
                }
                if stand.eines == .entscheidung {
                    NavigationLink(value: ChatEinstieg.karten) {
                        Label(stand.satz + " Ansehen", systemImage: "bell").frame(minHeight: 44)
                    }.accessibilityIdentifier("kompass-karten-oeffnen")
                }
                if stand.statusIstStoerung || !stand.abgleichWeg.isEmpty {
                    Text(stand.status).font(KP.dm(14))
                    if !stand.abgleichWeg.isEmpty && nova.basis?.eingeschraenkt != true {
                        NavigationLink(stand.abgleichWeg, value: MeineSeite.aufgaben).frame(minHeight: 44)
                    }
                }
                if !mappe.bereit {
                    Text("Dein Tag ist gerade nicht lesbar.")
                    Button("Erneut öffnen") { mappe.laden() }.frame(minHeight: 44)
                } else {
                    if let id = gespeichert, let a = mappe.plan.punkte.first(where: { $0.id == id }) {
                        Button { editor = a } label: {
                            Label("Gespeichert · " + ablageort(a, auswahl) + " · Ändern", systemImage: "checkmark.circle.fill")
                                .font(KP.dm(14, fett: true)).frame(minHeight: 44)
                        }.accessibilityIdentifier("einwurf-gesichert")
                    }
                    if let a = auswahl.fokus {
                        vorn(a, jetzt: zeit.date)
                    } else {
                        freieZeit(auswahl, jetzt: zeit.date)
                    }
                    if let schritt = mappe.schritt, schritt.danach.id == letzteAktion {
                        Button {
                            mappe.rueckgaengig()
                            letzteAktion = nil
                        } label: {
                            let name = schritt.danach.ruheBis != nil ? "Zurückgestellt" : "Erledigt"
                            Label(name + " · Rückgängig", systemImage: "arrow.uturn.backward")
                                .font(KP.dm(15, fett: true)).frame(minHeight: 44)
                        }
                    }
                }
                if !mappe.meldung.isEmpty { Text(mappe.meldung).font(KP.dm(14)).foregroundStyle(KP.rost) }
            }
            .padding(.horizontal,20).padding(.top,8).padding(.bottom,18)
            .background(KP.creme.opacity(0.98),in: RoundedRectangle(cornerRadius: 23))
        }
        .sheet(item: $klein) { a in
            KleinerSchritt(aufgabe: a).presentationDetents([.medium, .large])
        }
    }

    private func ablageort(_ a: Tagesaufgabe, _ tag: Tagesauswahl) -> String {
        if a.fertig { return "Erledigt" }
        if a.pausiert { return "Pausiert" }
        if a.projekt != .offen { return a.projekt.rawValue }
        if tag.eingang.contains(where: { $0.id == a.id }) { return "Eingang" }
        return tag.heute.contains(where: { $0.id == a.id }) ? "Heute" : "Später"
    }

    @ViewBuilder private func vorn(_ a: Tagesaufgabe, jetzt: Date) -> some View {
        HStack(spacing: 8) {
            KPSymbol.focus.bild()
            Text("DEIN FOKUS").font(KP.dm(12.5,fett: true)).tracking(1.3)
            Spacer()
            Button { editor = a } label: {
                KPSymbol.pencil.bild(18).frame(width: 44,height: 44).foregroundStyle(KP.wald)
            }.accessibilityLabel("Fokus bearbeiten")
        }.foregroundStyle(KP.rost)
        Text(verbatim: a.titel).font(KP.titel(31)).tracking(-1).lineLimit(3).accessibilityAddTraits(.isHeader)
        if a.faellig != nil || a.projekt != .offen {
            Text(Tageshilfe.hinweis(a, jetzt: jetzt)).font(KP.dm(14, fett: true)).foregroundStyle(KP.rost)
        }
        if let posten = a.festposten {
            Text(verbatim: [posten.fest, posten.jahr, posten.menge + " " + posten.einheit].joined(separator: " · ")).font(KP.dm(16))
            if let vergleich = posten.wertVergleich(in: mappe.plan, ohne: a.id) {
                Text(verbatim: vergleich).font(KP.dm(14, fett: true))
            }
        }
        if !a.naechster.isEmpty {
            Text(verbatim: a.naechster).font(KP.dm(16)).lineLimit(3)
        } else if (a.aufschuebe ?? 0) >= 2 || mappe.plan.uhr?.minuten == 2 && mappe.plan.uhr?.aufgabe == a.id {
            Text(verbatim: a.winzig).font(KP.dm(16)).lineLimit(4)
        }
        steuerung(a)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { hilfe(a) }.fixedSize()
            VStack(alignment: .leading, spacing: 0) { hilfe(a) }
        }.font(KP.dm(15, fett: true))
    }

    @ViewBuilder private func hilfe(_ a: Tagesaufgabe) -> some View {
        Button((a.aufschuebe ?? 0) >= 2 ? "Kleiner anfangen" : "Zu viel gerade?") { klein = a }.frame(minHeight: 44).accessibilityIdentifier("kleiner-schritt")
        Button("Später · " + pauseBis(a)) {
            var neu = a
            neu.kurzPausieren(jetzt: Date())
            if mappe.speichern(neu) { letzteAktion = a.id; gespeichert = nil }
        }.frame(minHeight: 44).accessibilityHint("Legt den Vorschlag kurz zur Seite. Die Frist bleibt bestehen.")
    }

    private func pauseBis(_ a: Tagesaufgabe) -> String {
        var probe = a
        probe.kurzPausieren(jetzt: Date())
        return probe.ruheBis.map(Tageshilfe.zeit) ?? ""
    }

    @ViewBuilder private func freieZeit(_ tag: Tagesauswahl, jetzt: Date) -> some View {
        if let ende = tag.heute.compactMap({ $0.ruheBis }).filter({ $0 > jetzt }).min() {
            Text("Kurze Pause bis " + Tageshilfe.zeit(ende)).font(KP.titel(26))
            Text("Die Fristen findest du in „Mein Tag“.").font(KP.dm(15))
        } else if tag.anzahlHeute > 0 {
            Text("Tagesaufgaben geschafft.").font(KP.titel(28))
            Text("Du hast heute " + String(tag.anzahlHeute) + (tag.anzahlHeute == 1 ? " Aufgabe erledigt." : " Aufgaben erledigt.")).font(KP.dm(15))
        } else if !tag.eingang.isEmpty {
            Text("Platz im Tagesplan.").font(KP.titel(28))
            Text("Im Eingang warten deine Ideen. Du kannst dir eine aussuchen.").font(KP.dm(15))
        } else {
            Text("Was möchtest du dir merken?").font(KP.titel(27))
            Text("Eine Sache reicht für den Anfang.").font(KP.dm(15))
        }
        if tag.eingang.isEmpty && tag.heute.isEmpty {
            Button { editor = Tagesaufgabe() } label: {
                Label("Gedanke festhalten", systemImage: "plus").font(KP.dm(16, fett: true))
                    .padding(.horizontal, 18).frame(minHeight: 46).foregroundStyle(KP.creme).background(KP.wald, in: Capsule())
            }
        } else {
            NavigationLink { TagesplanAnsicht().modifier(NovaTinte()) } label: {
                Label(tag.heute.isEmpty ? "Eingang ansehen" : "Aufgaben ansehen", systemImage: "tray")
                    .font(KP.dm(16, fett: true)).frame(minHeight: 44)
            }
        }
        if let a = tag.spaeter.first, let datum = a.faellig {
            Text("Als Nächstes · " + datum.formatted(.dateTime.day().month().locale(Locale(identifier: "de_DE"))) + " · " + a.titel)
                .font(KP.dm(14)).lineLimit(2)
        }
    }

    private func steuerung(_ a: Tagesaufgabe) -> some View {
        let zeit = mappe.plan.uhr.flatMap { $0.aufgabe == a.id ? $0 : nil } ?? Fokuszeit(aufgabe: a.id)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { aktionen(a,zeit) }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading,spacing: 8) { aktionen(a,zeit) }
        }
    }

    @ViewBuilder private func aktionen(_ a: Tagesaufgabe, _ zeit: Fokuszeit) -> some View {
        Fokusknopf(zeit: zeit, sichtbar: sichtbar).id(zeit.ende)
        Menu {
            ForEach([2,5,10,15,25,45,60],id: \.self) { min in
                Button("\(min) Minuten") { mappe.fokussieren(Fokuszeit(aufgabe: a.id,minuten: min)) }
            }
        } label: {
            HStack(spacing: 4) {
                KPSymbol.clock.bild(18)
                Text("\(zeit.minuten) Min.").font(KP.dm(15,fett: true))
                KPSymbol.down.bild(15)
            }.frame(minHeight: 44)
        }.accessibilityHint("Eine neue Dauer setzt die Fokuszeit zurück.")
        Button {
            var neu = a
            neu.abschliessen(am: Date())
            if mappe.speichern(neu) { letzteAktion = a.id; gespeichert = nil }
        } label: {
            KPSymbol.check.bild(21,2.15).frame(width: 44,height: 44).overlay(Circle().stroke(KP.wald.opacity(0.24)))
        }.accessibilityLabel("Abhaken: " + a.titel)
    }
}

private struct Fokusknopf: View {
    let zeit: Fokuszeit
    let sichtbar: Bool
    @EnvironmentObject private var mappe: Tagesmappe

    var body: some View {
        if sichtbar, !abgelaufen, let ende = zeit.ende, ende > Date() {
            TimelineView(.periodic(from: .now, by: 1)) { t in
                if t.date < ende { knopf(t.date) }
                else { knopf(ende).onAppear { abgelaufen = true } }
            }
        } else { knopf(Date()) }
    }
    @State private var abgelaufen = false

    private func knopf(_ jetzt: Date) -> some View {
        let rest = zeit.sekunden(jetzt)
        let laeuft = zeit.ende != nil && rest > 0
        let titel = laeuft ? "Pause" : zeit.rest != nil ? "Weiter" : rest == 0 ? "Verlängern" : "Loslegen"
        return Button {
            var neu = zeit
            neu.umschalten(Date())
            abgelaufen = false
            mappe.fokussieren(neu)
        } label: {
            HStack(spacing: 7) {
                if laeuft { Image(systemName: "pause.fill") } else { KPSymbol.play.bild(16) }
                Text(titel)
                if laeuft || zeit.rest != nil { Text(String(format: "%d:%02d",rest/60,rest%60)).monospacedDigit() }
            }
            .font(KP.dm(15.2,fett: true)).foregroundStyle(KP.creme)
            .padding(.horizontal,18).frame(minHeight: 45).background(KP.wald,in: Capsule())
        }
    }
}

struct Tageskapitel: View {
    @Binding var filter: Tagesfilter
    @Binding var editor: Tagesaufgabe?
    let nachOben: () -> Void
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var nova: Nova
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @State private var alle = false
    @State private var letzterHaken: UUID?

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let tag = Tagesauswahl(mappe.plan, jetzt: zeit.date)
            let gesamt = tag.heute.count + tag.anzahlHeute
            VStack(alignment: .leading,spacing: 12) {
                HStack {
                    KPSymbol.cal.bild()
                    Text(zeit.date,format: .dateTime.weekday(.wide).locale(Locale(identifier: "de_DE")))
                        .textCase(.uppercase).tracking(1.52).font(KP.dm(12.5,fett: true))
                }.foregroundStyle(KP.gold)
                (Text("Mein ").font(KP.titel(62)) + Text("Tag").font(KP.titel(62,kursiv: true)))
                    .tracking(-3).accessibilityAddTraits(.isHeader)
                if mappe.bereit {
                    HStack {
                        Text(gesamt == 0 ? "Heute ist noch nichts eingeplant." : "\(tag.anzahlHeute) von \(gesamt) erledigt").font(KP.dm(16))
                        ProgressView(value: Double(tag.anzahlHeute),total: Double(max(1,gesamt)))
                            .tint(KP.gold).accessibilityHidden(true)
                            .animation(ruhig ? nil : .easeInOut, value: tag.anzahlHeute)
                    }
                    liste(tag).padding(.top,10)
                } else {
                    Button("Mein Tag erneut öffnen") { mappe.laden() }.frame(minHeight: 44)
                }
                NavigationLink { TagesplanAnsicht().modifier(NovaTinte()) } label: {
                    Label("Vollständiger Tagesplan", systemImage: "calendar").frame(minHeight: 44)
                }.accessibilityIdentifier("startblatt-mein-tag")
                    .padding(.horizontal, 12).background(KP.tief.opacity(0.7), in: Capsule())
                if mappe.schritt != nil {
                    Button("Letzte Änderung rückgängig") { mappe.rueckgaengig() }.frame(minHeight: 44)
                }
            }.foregroundStyle(KP.creme)
        }
    }

    private func liste(_ tag: Tagesauswahl) -> some View {
        let zeilen = zeilenFuerAnzeige(tag)
        return VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { tabs }.fixedSize()
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112))]) { tabs }
            }.background(KP.wald.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            if filter == .gedanken {
                if nova.basis?.eingeschraenkt == true {
                    Text("Gedanken ordnen ist in dieser Sitzung nicht verfügbar.").padding()
                } else {
                    if let pause = mappe.plan.pause { Text(pause.meldung).padding() }
                    let punkte = nova.gedankenKarte.punkte
                    ForEach(Array(punkte.prefix(3).indices),id: \.self) { i in
                        Text(verbatim: punkte[i].titel).font(KP.dm(17,fett: true)).padding(.top,10)
                    }
                    if punkte.isEmpty && !nova.gedankenText.isEmpty {
                        Text(verbatim: nova.gedankenText).lineLimit(3).padding(.top,10)
                    }
                    NavigationLink("Gedanken ordnen", value: GedankenZiel.ordnen).frame(minHeight: 60)
                }
            } else {
                if zeilen.isEmpty {
                    Text(filter == .heute ? "Heute ist nichts mehr offen." : "Keine Einträge").padding()
                }
                ForEach(Array(zeilen.prefix(alle ? zeilen.count : 3))) { a in
                    reihe(a, fokus: tag.fokus?.id == a.id)
                    Divider()
                }
                if zeilen.count > 3 {
                    Button(alle ? "Weniger anzeigen" : "Alle \(zeilen.count) anzeigen") { alle.toggle() }.frame(minHeight: 44)
                }
                Button {
                    var a = Tagesaufgabe()
                    if filter == .heute { a.geplantAm = Date() }
                    editor = a
                } label: {
                    HStack { KPSymbol.plus.bild(17); Text("Neue Aufgabe") }
                        .font(KP.dm(14.4,fett: true)).foregroundStyle(KP.rost).frame(minHeight: 44)
                }
            }
            if !mappe.meldung.isEmpty { Text(mappe.meldung).foregroundStyle(KP.rost) }
        }.foregroundStyle(KP.wald).padding(12).background(KP.creme.opacity(0.98),in: RoundedRectangle(cornerRadius: 24))
    }

    // Nur ein erfolgreich gespeicherter Abschluss bleibt sichtbar, bis der Tab wechselt.
    private func zeilenFuerAnzeige(_ tag: Tagesauswahl) -> [Tagesaufgabe] {
        switch filter {
        case .heute:
            if let a = tag.erledigt.first(where: { $0.id == letzterHaken }),
               !tag.heute.contains(where: { $0.id == a.id }) { return [a] + tag.heute }
            let ids = Set(tag.prioritaeten.map(\.id))
            return tag.prioritaeten + tag.heute.filter { !ids.contains($0.id) }
        case .eingang: return tag.eingang
        case .spaeter: return tag.spaeter
        case .gedanken: return []
        case .erledigt: return tag.erledigt
        }
    }

    private var tabs: some View {
        ForEach(Tagesfilter.allCases,id: \.self) { tab in
            Button { filter = tab; alle = false; letzterHaken = nil } label: {
                Text(tab.rawValue).font(KP.dm(14,fett: true)).padding(.horizontal,7)
                    .frame(minHeight: 44).foregroundStyle(filter == tab ? KP.creme : KP.wald)
                    .background(filter == tab ? KP.wald : Color.clear,in: Capsule())
            }.accessibilityAddTraits(filter == tab ? .isSelected : [])
        }
    }

    private func reihe(_ a: Tagesaufgabe, fokus: Bool) -> some View {
        let fertig = filter == .erledigt || (filter == .heute && a.id == letzterHaken && a.erledigtAm != nil)
        return HStack(spacing: 4) {
            if fertig {
                KPSymbol.check.bild(16).foregroundStyle(KP.creme).padding(4).background(KP.wald,in: Circle()).frame(width: 44)
            } else {
                Button {
                    var neu = a
                    neu.abschliessen(am: Date())
                    if mappe.speichern(neu), filter == .heute { letzterHaken = a.id }
                } label: {
                    Circle().stroke(KP.wald,lineWidth: 1.45).frame(width: 24,height: 24).frame(width: 44,height: 44)
                }.accessibilityLabel("Abhaken: " + a.titel)
            }
            Button { editor = a } label: {
                VStack(alignment: .leading,spacing: 2) {
                    Text(verbatim: a.titel).font(KP.dm(18.3,fett: true)).strikethrough(fertig)
                    if !fertig && a.projekt != .offen {
                        Text(a.projekt.rawValue).font(KP.dm(13, fett: true)).foregroundStyle(KP.rost)
                    }
                    if !fertig, let bis = a.ruheBis, bis > Date() {
                        Text("Zurück ab " + Tageshilfe.zeit(bis)).font(KP.dm(14))
                    }
                    if let datum = fertig ? a.erledigtAm : a.faellig {
                        Text(datum,format: .dateTime.day().month().hour().minute()).font(KP.dm(14))
                    } else if !a.naechster.isEmpty {
                        Text(verbatim: a.naechster).font(KP.dm(14)).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity,minHeight: 44,alignment: .leading)
            }
            if !fertig {
                Button {
                    if !fokus { mappe.fokussieren(Fokuszeit(aufgabe: a.id)) }
                    nachOben()
                } label: {
                    KPSymbol.focus.bild().foregroundStyle(fokus ? KP.rost : KP.wald).frame(width: 44,height: 44)
                }.accessibilityLabel("Fokussieren: " + a.titel)
            }
        }.frame(minHeight: 73).foregroundStyle(fertig ? Color(hex: 0x506867) : KP.wald)
    }
}
