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
    let planen: () -> Void
    let waehlen: () -> Void
    @EnvironmentObject private var mappe: Tagesmappe
    @EnvironmentObject private var nova: Nova
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let auswahl = Tagesauswahl(mappe.plan, jetzt: zeit.date)
            let stand = Startblatt.aus(nova, planLesbar: mappe.bereit, plan: mappe.plan, jetzt: zeit.date)
            let hinweis = nova.umstellungOffen(vordergrund: phase == .active)
            VStack(alignment: .leading, spacing: 6) {
                if let hinweis {
                    UmstellungsKarte(hinweis: hinweis)
                        .environment(\.colorScheme, .dark)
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
                if !mappe.meldung.isEmpty { Text(mappe.meldung).font(KP.dm(14)).foregroundStyle(KP.gold) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(KP.creme)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Rectangle().fill(KP.creme.opacity(0.16)).frame(height: 1)
            }
        }
        .sheet(item: $klein) { a in
            KleinerSchritt(aufgabe: a).presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private func vorn(_ a: Tagesaufgabe, jetzt: Date) -> some View {
        HStack(spacing: 8) {
            KPSymbol.focus.bild()
            Text("JETZT").font(KP.dm(12.5,fett: true)).tracking(1.3)
            Spacer()
            Button { editor = a } label: {
                KPSymbol.pencil.bild(18).frame(width: 44,height: 44).foregroundStyle(KP.creme)
            }.accessibilityLabel("Fokus bearbeiten")
        }.foregroundStyle(KP.gold)
        Text(verbatim: a.titel).font(KP.titel(33)).tracking(-1).lineLimit(3).accessibilityAddTraits(.isHeader)
        if a.faellig != nil || a.projekt != .offen {
            Text(Tageshilfe.hinweis(a, jetzt: jetzt)).font(KP.dm(14, fett: true)).foregroundStyle(KP.gold)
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
        let ids = Set(tag.eingang.map(\.id))
        let neu = mappe.plan.punkte.last { ids.contains($0.id) }
        if let ende = tag.heute.compactMap({ $0.ruheBis }).filter({ $0 > jetzt }).min() {
            marke("PAUSE")
            Text("Weiter um " + Tageshilfe.zeit(ende)).font(KP.titel(32))
            Text("Die Fristen bleiben in „Mein Tag“ sichtbar.").font(KP.dm(15))
        } else if tag.anzahlHeute > 0 {
            marke("MEIN TAG")
            Text("Geschafft.").font(KP.titel(34, kursiv: true)).accessibilityAddTraits(.isHeader)
            Text(tag.anzahlHeute == 1 ? "Eine Aufgabe abgehakt." : "\(tag.anzahlHeute) Aufgaben abgehakt.")
                .font(KP.dm(16))
            if neu != nil {
                Button("Etwas aus dem Eingang wählen", action: waehlen)
                    .foregroundStyle(KP.gold).frame(minHeight: 44)
            }
        } else if let a = neu {
            marke(a.projekt == .offen ? "IM EINGANG" : "EINGANG · " + a.projekt.rawValue.uppercased())
            Button { editor = a } label: {
                Text(verbatim: a.titel).font(KP.titel(32)).tracking(-1).lineLimit(3)
                    .multilineTextAlignment(.leading).frame(minHeight: 44)
            }.accessibilityHint("Öffnet den Eintrag zum Bearbeiten.")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { vorschlag(a, mehr: ids.count > 1) }.fixedSize()
                VStack(alignment: .leading, spacing: 0) { vorschlag(a, mehr: ids.count > 1) }
            }.padding(.top, 6)
        } else {
            marke("DEIN FOKUS")
            Text("Was zählt heute?").font(KP.titel(33)).tracking(-1)
                .accessibilityAddTraits(.isHeader)
            Button(action: planen) {
                HStack(spacing: 10) {
                    KPSymbol.plus.bild(17)
                    Text("Eine Aufgabe festlegen").font(KP.dm(16, fett: true))
                    Spacer()
                    Image(systemName: "arrow.right")
                }.padding(.horizontal, 20).frame(minHeight: 52)
                    .foregroundStyle(KP.tief).background(KP.gold, in: Capsule())
            }.padding(.top, 10).accessibilityIdentifier("fokus-planen")
        }
        if neu == nil, let a = tag.spaeter.first, let datum = a.faellig {
            Button { editor = a } label: {
                Text(datum.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE"))) + " · " + a.titel)
                    .font(KP.dm(15)).lineLimit(2).frame(minHeight: 44)
            }
        }
    }

    private func marke(_ text: String) -> some View {
        HStack(spacing: 8) {
            KPSymbol.focus.bild(17)
            Text(text).font(KP.dm(12, fett: true)).tracking(1.6)
        }.foregroundStyle(KP.gold).padding(.bottom, 2)
    }

    @ViewBuilder private func vorschlag(_ a: Tagesaufgabe, mehr: Bool) -> some View {
        Button {
            var zeit = Fokuszeit(aufgabe: a.id)
            zeit.umschalten(Date())
            mappe.fokussieren(zeit)
            gespeichert = nil
        } label: {
            Label("5 Min. starten", systemImage: "play.fill")
                .font(KP.dm(16, fett: true)).padding(.horizontal, 20)
                .frame(minHeight: 50).foregroundStyle(KP.tief).background(KP.gold, in: Capsule())
        }.accessibilityIdentifier("fokus-direkt")
        if mehr {
            Button("Andere wählen", action: waehlen).font(KP.dm(15, fett: true)).frame(minHeight: 44)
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
            KPSymbol.check.bild(21,2.15).frame(width: 45,height: 45).overlay(Circle().stroke(KP.creme.opacity(0.44)))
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
                ZStack {
                    Circle().stroke(KP.tief.opacity(0.2), lineWidth: 2)
                    Circle().trim(from: 0, to: CGFloat(rest) / CGFloat(max(1, zeit.minuten * 60)))
                        .stroke(KP.tief, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: laeuft ? "pause.fill" : "play.fill").font(.system(size: 10))
                }.frame(width: 24, height: 24).accessibilityHidden(true)
                if laeuft || zeit.rest != nil {
                    Text(String(format: "%d:%02d",rest/60,rest%60)).monospacedDigit()
                } else { Text(titel) }
            }
            .font(KP.dm(15.2,fett: true)).foregroundStyle(KP.tief)
            .padding(.horizontal,15).frame(minHeight: 49).background(KP.gold,in: Capsule())
            .accessibilityLabel(titel)
            .accessibilityValue(laeuft || zeit.rest != nil ? String(format: "%d:%02d", rest/60, rest%60) : "\(zeit.minuten) Minuten")
        }.accessibilityIdentifier("fokus-uhr")
    }
}

struct Tageskapitel: View {
    @Binding var filter: Tagesfilter
    @Binding var editor: Tagesaufgabe?
    let quelle: AppleUebersicht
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
                (Text("Mein ").font(KP.titel(46)) + Text("Tag").font(KP.titel(46,kursiv: true)))
                    .tracking(-1.6).accessibilityAddTraits(.isHeader)
                if mappe.bereit {
                    if gesamt > 0 {
                        HStack {
                            Text("Nova · \(tag.anzahlHeute) von \(gesamt) erledigt").font(KP.dm(16))
                            ProgressView(value: Double(tag.anzahlHeute),total: Double(max(1,gesamt)))
                                .tint(KP.gold).accessibilityHidden(true)
                                .animation(ruhig ? nil : .easeInOut, value: tag.anzahlHeute)
                        }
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
            HStack {
                Text(filter.rawValue).font(KP.dm(20, fett: true))
                Spacer()
                Menu {
                    Picker("Anzeige", selection: $filter) {
                        ForEach(Tagesfilter.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
                    }
                } label: {
                    Label("Ansicht", systemImage: "slider.horizontal.3")
                        .font(KP.dm(14, fett: true)).padding(.horizontal, 12).frame(minHeight: 44)
                        .background(KP.wald.opacity(0.07), in: Capsule())
                }
            }.padding(.horizontal, 6)
            .onChange(of: filter) { _, _ in alle = false; letzterHaken = nil }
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
                if zeilen.isEmpty && apple.isEmpty && !quelle.laedt {
                    Text(filter == .heute ? "Keine offenen Nova-Aufgaben für heute." : "Keine Nova-Einträge").padding()
                }
                if !apple.isEmpty {
                    ForEach(Array(apple.prefix(alle ? apple.count : 2))) { eintrag in
                        AppleZeile(zeile: eintrag).padding(.vertical, 4)
                        Divider()
                    }
                }
                ForEach(Array(zeilen.prefix(alle ? zeilen.count : 3))) { a in
                    reihe(a, fokus: tag.fokus?.id == a.id)
                    Divider()
                }
                if zeilen.count > 3 || apple.count > 2 {
                    Button(alle ? "Weniger anzeigen" : "Alle \(zeilen.count + apple.count) anzeigen") { alle.toggle() }.frame(minHeight: 44)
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

    private var apple: [AppleTag.Zeile] {
        switch filter {
        case .heute: return quelle.tag.heute
        case .eingang: return quelle.tag.eingang
        case .spaeter: return quelle.tag.spaeter
        case .gedanken, .erledigt: return []
        }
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
