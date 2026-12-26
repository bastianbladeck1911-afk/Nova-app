import SwiftUI

enum ChatEinstieg: Hashable { case text, mikrofon, karten }
private enum KompassZiel: Hashable { case eingang }
private enum Kapitel: Hashable { case jetzt, tag, karte }

struct KompassStart: View {
    let menue: () -> Void
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @Environment(\.scenePhase) private var phase
    @State private var morgen: CGFloat = 0
    @State private var tag: CGFloat = 0
    @State private var karte: CGFloat = 0
    @State private var editor: Tagesaufgabe?
    @State private var gespeichert: UUID?
    @State private var filter = Tagesfilter.heute
    @State private var sichtbar = false
    @State private var kopfHoehe: CGFloat = 44
    @State private var fussHoehe: CGFloat = 60
    @State private var ausEinwurf: UUID?
    @FocusState private var schreibt: Bool

    private var nacht: Bool { tag > 0.48 && karte < 0.88 }
    private var tinte: Color { nacht ? KP.creme : KP.wald }

    var body: some View {
        GeometryReader { geo in
            let h = max(280, geo.size.height-kopfHoehe-fussHoehe-6)
            ZStack {
                Bergsee(morgen: morgen, tag: tag, karte: karte, ruhig: ruhig)
                if karte > 0 {
                    Papier().fill(KP.sand)
                        .offset(y: (1-karte)*(geo.size.height+120)-40)
                        .ignoresSafeArea().allowsHitTesting(false)
                }
                VStack(spacing: 0) {
                    kopf.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { kopfHoehe = $0 }
                    MitAppleTerminen(automatisch: true) { quelle in
                        kapitel(h, quelle)
                    }
                    eingabe.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fussHoehe = $0 }
                }
                .padding(.vertical, 3)
                .modifier(Ankunft(wert: morgen))
                if !ruhig && phase == .active {
                    VStack {
                        Text("N.O.V.A.").font(KP.titel(48)).tracking(3.8)
                        Text("Entsperrt").font(KP.dm(16))
                    }.position(x: geo.size.width/2, y: geo.size.height*0.56)
                        .foregroundStyle(KP.creme).modifier(Ankunft(wert: morgen, marke: true))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                Kompass(fortschritt: morgen,
                        ziel: CGPoint(x: 39, y: geo.safeAreaInsets.top+kopfHoehe/2+3),
                        nacht: nacht, winkel: ruhig ? 0 : 46*sin(tag * .pi))
                    .ignoresSafeArea()
            }
        }
        .buttonStyle(.plain)
        .font(KP.dm()).foregroundStyle(KP.wald).tint(KP.wald)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: KompassZiel.self) { _ in
            KompassEingangAnsicht().modifier(NovaTinte())
        }
        .navigationDestination(for: AppleZiel.self) { ziel in
            switch ziel {
            case .plan: ApplePlan().modifier(NovaTinte())
            case .auswahl: PrivatwahlAnsicht().modifier(NovaTinte())
            }
        }
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { zug in
            let weg = zug.translation
            if !schreibt && weg.width > 70 && abs(weg.height) < weg.width * 0.6 { menue() }
        })
        .sheet(item: $editor, onDismiss: { ausEinwurf = nil }) { a in
            Tageseditor(aufgabe: a) { neu in
                if neu.id == ausEinwurf {
                    nova.einwurf = ""
                    nova.entwuerfeSichern()
                }
                gespeichert = neu.id
            }.modifier(NovaTinte())
        }
        .onAppear { sichtbar = true }
        .onChange(of: schreibt) { _, an in if an { gespeichert = nil } }
        .task(id: phase) {
            guard phase == .active else { return }
            await Task.yield()
            if !Task.isCancelled { aufgehen() }
        }
        .onDisappear { sichtbar = false }
        .task(id: gespeichert) {
            guard gespeichert != nil else { return }
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            gespeichert = nil
        }
        .onChange(of: ruhig) { _, neu in if neu { morgen = 1 } }
        .task {
            if !nova.basisLaedt { await nova.auffrischen(automatisch: true) }
        }
    }

    private func aufgehen() {
        guard phase == .active, morgen == 0, nova.gekoppelt, nova.basis != nil else { return }
        withAnimation(ruhig ? nil : .easeOut(duration: 0.85)) { morgen = 1 }
    }

    private func kapitel(_ hoehe: CGFloat, _ quelle: AppleUebersicht) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Begruessung().padding(.top, 16)
                        Tagesausblick(quelle: quelle)
                        Spacer(minLength: 18)
                        Fokuskarte(editor: $editor, gespeichert: $gespeichert, sichtbar: sichtbar && phase == .active && tag < 1)
                        sprung("Mein Tag", .tag, proxy)
                    }
                    .padding(.horizontal, 22).frame(maxWidth: 620, minHeight: hoehe)
                    .id(Kapitel.jetzt)
                    .onGeometryChange(for: CGFloat.self) { g in
                        let r = g.frame(in: .named("kompass"))
                        return min(1,max(0,-r.minY/max(1,r.height)))
                    } action: { tag = $0 }
                    VStack(spacing: 0) {
                        Tageskapitel(filter: $filter, editor: $editor, quelle: quelle) { springe(.jetzt, proxy) }
                            .padding(.top, 38)
                        Spacer(minLength: 24)
                        sprung("Meine Bereiche", .karte, proxy)
                    }
                    .padding(.horizontal, 22).frame(maxWidth: 620, minHeight: hoehe)
                    .id(Kapitel.tag)
                    Atlas(fortschritt: ruhig ? 1 : karte) {
                        filter = .gedanken
                        springe(.tag, proxy)
                    }
                    .frame(maxWidth: 520, minHeight: hoehe, alignment: .top)
                    .frame(maxWidth: .infinity)
                    .background(KP.sand)
                    .id(Kapitel.karte)
                    .onGeometryChange(for: CGFloat.self) { g in
                        let y = g.frame(in: .named("kompass")).minY
                        return min(1,max(0,1-y/hoehe))
                    } action: { karte = $0 }
                }.frame(maxWidth: .infinity)
            }.coordinateSpace(name: "kompass").scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
        }
    }

    private func springe(_ ziel: Kapitel, _ proxy: ScrollViewProxy) {
        withAnimation(ruhig ? nil : .easeInOut(duration: 0.46)) { proxy.scrollTo(ziel, anchor: .top) }
    }

    private func sprung(_ titel: String, _ ziel: Kapitel, _ proxy: ScrollViewProxy) -> some View {
        Button { springe(ziel,proxy) } label: {
            HStack(spacing: 5) { Text(titel); KPSymbol.down.bild(17) }
                .font(KP.dm(14,fett: true)).foregroundStyle(KP.creme)
                .shadow(color: KP.tief,radius: 3).frame(minHeight: 44)
        }
    }

    private var kopf: some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 34,height: 44)
            NavigationLink(value: KompassZiel.eingang) {
                HStack(spacing: 6) {
                    Image(systemName: "tray").font(.system(size: 18, weight: .medium))
                    Text("Eingang").font(KP.dm(16, fett: true)).lineLimit(1).minimumScaleFactor(0.72)
                }
                .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
                .background(KP.creme.opacity(nacht ? 0.12 : 0.66), in: Capsule())
            }.accessibilityLabel("Eingang öffnen").accessibilityIdentifier("start-eingang")
            Spacer(minLength: 0)
            NavigationLink(value: Bereich.haus) {
                KPSymbol.home.bild(20).frame(width: 44, height: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46), in: Circle())
            }.accessibilityLabel("Haussteuerung öffnen").accessibilityIdentifier("start-haus")
            NavigationLink(value: ChatEinstieg.text) {
                Image(systemName: "bubble.left").font(.system(size: 19, weight: .medium)).frame(width: 44, height: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46), in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if !nova.chatEntwurf.isEmpty {
                            Circle().fill(KP.rost).frame(width: 9, height: 9).padding(4)
                        }
                    }
            }.accessibilityLabel(nova.chatEntwurf.isEmpty ? "Frag Nova" : "Chatentwurf öffnen")
                .accessibilityIdentifier("start-chat")
            Button(action: menue) {
                KPSymbol.menu.bild(18).frame(width: 44,height: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46),in: Circle())
                    .overlay(Circle().stroke(tinte.opacity(0.2)))
            }.accessibilityLabel("Menü öffnen").accessibilityIdentifier("menue-oeffnen")
        }.foregroundStyle(tinte).padding(.horizontal,22)
            .background((nacht ? KP.tief : KP.sand).opacity(tag > 0.15 && tag < 0.85 || karte > 0.7 && karte < 1 ? 0.85 : 0))
    }

    private func ablageort(_ a: Tagesaufgabe, _ tag: Tagesauswahl) -> String {
        if a.fertig { return "Erledigt" }
        if a.pausiert { return "Pausiert" }
        if a.projekt != .offen { return a.projekt.rawValue }
        if tag.eingang.contains(where: { $0.id == a.id }) { return "Eingang" }
        return tag.heute.contains(where: { $0.id == a.id }) ? "Heute" : "Später"
    }

    private var eingabe: some View {
        VStack(spacing: 5) {
            if let id = gespeichert, !schreibt, nova.einwurf.isEmpty,
               let a = mappe.plan.punkte.first(where: { $0.id == id }) {
                let tag = Tagesauswahl(mappe.plan, jetzt: Date())
                Button { editor = a } label: {
                    Label("Gespeichert · " + ablageort(a, tag) + " · Ändern", systemImage: "checkmark.circle.fill")
                        .font(KP.dm(14, fett: true)).frame(minHeight: 44)
                }.accessibilityIdentifier("einwurf-gesichert")
            } else if schreibt || !nova.einwurf.isEmpty {
                HStack {
                    Text(ziel).font(KP.dm(14, fett: true))
                    Spacer()
                    if nova.einwurf.count > 140 {
                        Text("\(nova.einwurf.count)/160").font(KP.dm(14))
                            .foregroundStyle(nova.einwurf.count > 160 ? KP.rost : KP.wald)
                    }
                    if schreibt {
                        Button { schreibt = false } label: {
                            Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 44)
                        }.accessibilityLabel("Tastatur schließen")
                    }
                }.padding(.leading, 14)
            }
            HStack(spacing: 6) {
                Button {
                    schreibt = false
                    let a = Tagesaufgabe(titel: nova.einwurf)
                    ausEinwurf = a.id
                    editor = a
                } label: {
                    KPSymbol.plus.bild(19).frame(width: 44, height: 44)
                        .background(KP.wald.opacity(0.08), in: Circle())
                }.accessibilityLabel("Mit Datum oder Projekt festhalten")
                    .accessibilityIdentifier("start-einwurf").disabled(!mappe.bereit)

                TextField("Gedanke festhalten …", text: $nova.einwurf,
                          prompt: Text("Gedanke festhalten …").foregroundColor(KP.wald.opacity(0.75)),
                          axis: .vertical)
                    .lineLimit(1...3).focused($schreibt)
                    .autocorrectionDisabled(true)
                    .font(KP.dm(16)).frame(minHeight: 44)
                    .accessibilityIdentifier("kompass-eingabe")
                    .disabled(!mappe.bereit)

                if schreibt || !nova.einwurf.isEmpty {
                    Button(action: festhalten) {
                        Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(KP.creme)
                            .frame(width: 44, height: 44).background(KP.wald, in: Circle())
                    }.accessibilityLabel("Gedanke speichern").accessibilityIdentifier("kompass-speichern")
                        .disabled(!mappe.bereit || !einwurfGueltig)
                } else {
                    NavigationLink(value: ChatEinstieg.mikrofon) {
                        KPSymbol.mic.bild(23).foregroundStyle(KP.creme)
                            .frame(width: 44, height: 44).background(KP.wald, in: Circle())
                    }.accessibilityLabel("Mit Nova sprechen")
                        .disabled(nova.basisLaedt || nova.unterwegs != nil || nova.chatUngeklaert)
                }
            }
        }
        .padding(8).foregroundStyle(KP.wald).background(KP.creme, in: RoundedRectangle(cornerRadius: 30))
        .overlay(RoundedRectangle(cornerRadius: 30).stroke(KP.wald.opacity(0.16)))
        .shadow(color: KP.tief.opacity(0.18),radius: 14,y: 6)
        .frame(maxWidth: 576).padding(.horizontal, 18)
        .layoutPriority(1)
    }

    private var einwurfGueltig: Bool {
        nova.einwurf.count <= 160 && !nova.einwurf.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var ziel: String {
        let vorschlag = Tagesprojekt.vorschlag(nova.einwurf)
        return vorschlag == .offen ? "Eingang" : "Eingang · " + vorschlag.rawValue
    }

    private func festhalten() {
        let a = Tagesaufgabe(titel: nova.einwurf)
        guard a.gueltig, mappe.speichern(a) else { return }
        gespeichert = a.id
        nova.einwurf = ""
        nova.entwuerfeSichern()
        schreibt = false
    }
}

private struct Ankunft: AnimatableModifier {
    var wert: CGFloat
    var marke = false
    var animatableData: CGFloat {
        get { wert }
        set { wert = newValue }
    }
    func body(content: Content) -> some View {
        let anteil = KP.weich(wert,0.44,0.96)
        content.opacity(marke ? 1-KP.weich(wert,0.26,0.54) : max(0.02,anteil))
    }
}

private struct Begruessung: View {
    var body: some View {
        TimelineView(.everyMinute) { zeit in
            let jetzt = zeit.date
            let stunde = Calendar.current.component(.hour, from: jetzt)
            let gruss = stunde < 5 || stunde >= 18 ? "Guten Abend" : stunde < 11 ? "Guten Morgen" : "Guten Tag"
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    KPSymbol.sun.bild(22).foregroundStyle(KP.rost)
                    Text(jetzt, format: .dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
                        .font(KP.dm(14.4,fett: true))
                    Circle().fill(KP.rost).frame(width: 4,height: 4)
                    Text(jetzt,format: .dateTime.hour().minute().locale(Locale(identifier: "de_DE"))) + Text(" Uhr")
                }.font(KP.dm(14.4))
                (Text(gruss).font(KP.titel(55.7)) + Text(".").font(KP.titel(58,kursiv: true)).foregroundColor(KP.rost))
                    .tracking(-2.6).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            }.frame(maxWidth: .infinity,alignment: .leading)
        }
    }
}

private struct Papier: Shape {
    func path(in rect: CGRect) -> Path {
        KPSymbol.papier.pfad.applying(.init(scaleX: rect.width/420, y: (rect.height+100)/961))
    }
}
