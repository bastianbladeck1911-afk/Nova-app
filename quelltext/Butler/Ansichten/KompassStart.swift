import SwiftUI

enum ChatEinstieg: Hashable { case text, mikrofon, karten }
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
                    kapitel(h)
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
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { zug in
            let weg = zug.translation
            if weg.width > 70 && abs(weg.height) < weg.width * 0.6 { menue() }
        })
        .sheet(item: $editor) { a in Tageseditor(aufgabe: a) { gespeichert = $0.id }.modifier(NovaTinte()) }
        .onAppear { sichtbar = true }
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

    private func kapitel(_ hoehe: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Begruessung().padding(.top, 16)
                        Tagesausblick(sichtbar: sichtbar && phase == .active && tag < 1)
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
                        Tageskapitel(filter: $filter, editor: $editor) { springe(.jetzt, proxy) }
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
            Text("N.O.V.A.").font(KP.titel(23)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.55)
            Spacer(minLength: 0)
            NavigationLink(value: Bereich.haus) {
                KPSymbol.home.bild(20).frame(width: 44, height: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46), in: Circle())
            }.accessibilityLabel("Haussteuerung öffnen").accessibilityIdentifier("start-haus")
            Button { editor = Tagesaufgabe() } label: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        KPSymbol.plus.bild(18)
                        Text("Festhalten").font(KP.dm(15,fett: true))
                    }.fixedSize()
                    KPSymbol.plus.bild()
                }.padding(.horizontal, 12).frame(minWidth: 44,minHeight: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46),in: Capsule())
                    .overlay(Capsule().stroke(tinte.opacity(0.2)))
            }.accessibilityLabel("Festhalten").accessibilityIdentifier("start-einwurf").disabled(!mappe.bereit)
            Button(action: menue) {
                KPSymbol.menu.bild(18).frame(width: 44,height: 44)
                    .background(KP.creme.opacity(nacht ? 0.12 : 0.46),in: Circle())
                    .overlay(Circle().stroke(tinte.opacity(0.2)))
            }.accessibilityLabel("Menü öffnen").accessibilityIdentifier("menue-oeffnen")
        }.foregroundStyle(tinte).padding(.horizontal,22)
            .background((nacht ? KP.tief : KP.sand).opacity(tag > 0.15 && tag < 0.85 || karte > 0.7 && karte < 1 ? 0.85 : 0))
    }

    private var eingabe: some View {
        HStack(spacing: 8) {
            NavigationLink(value: ChatEinstieg.text) {
                HStack(spacing: 14) {
                    HStack(spacing: 2) {
                        ForEach([7,15,23,11,18,8], id: \.self) { h in
                            Capsule().fill(h == 23 ? KP.rost : KP.wald).frame(width: 2.6,height: CGFloat(h))
                        }
                    }.accessibilityHidden(true)
                    Text(nova.chatEntwurf.isEmpty ? "Frag Nova …" : nova.chatEntwurf).lineLimit(1)
                    Spacer(minLength: 0)
                }.padding(.leading, 20).frame(minHeight: 44).contentShape(Rectangle())
            }
            NavigationLink(value: ChatEinstieg.mikrofon) {
                KPSymbol.mic.bild(23).foregroundStyle(KP.creme)
                    .frame(width: 44,height: 44).background(KP.wald,in: Circle())
            }.accessibilityLabel("Mit Nova sprechen")
                .disabled(nova.basisLaedt || nova.unterwegs != nil || nova.chatUngeklaert)
        }
        .padding(8).padding(.leading,-8).background(KP.creme,in: Capsule())
        .overlay(Capsule().stroke(KP.wald.opacity(0.16)))
        .shadow(color: KP.tief.opacity(0.18),radius: 14,y: 6)
        .frame(maxWidth: 576).padding(.horizontal,22)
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
