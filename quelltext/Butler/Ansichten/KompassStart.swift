import SwiftUI

enum ChatEinstieg: Hashable { case text, mikrofon, karten }
private enum KompassZiel: Hashable { case eingang }
private enum Kapitel: String, CaseIterable {
    case jetzt = "Jetzt", tag = "Mein Tag", sitzung = "Sitzung", karte = "Bereiche"

    var bild: String {
        switch self {
        case .jetzt: return "scope"
        case .tag: return "calendar"
        case .sitzung: return "square.and.pencil"
        case .karte: return "map"
        }
    }
}

struct KompassStart: View {
    let menue: () -> Void
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var mappe: Tagesmappe
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var schema
    @Environment(\.dynamicTypeSize) private var schrift
    @State private var kapitel = Kapitel.jetzt
    @State private var editor: Tagesaufgabe?
    @State private var gespeichert: UUID?
    @State private var filter = Tagesfilter.heute
    @State private var sichtbar = false
    @State private var ausEinwurf: UUID?
    @State private var notiz = Schnellnotiz()
    @FocusState private var schreibt: Bool

    private var nacht: Bool { schema == .dark }
    private var himmel: Color { nacht ? KP.tief : Color(hex: 0xfff0d9) }
    private var sitzung: Bool { kapitel == .sitzung }
    private var hell: Bool { (kapitel == .jetzt && !nacht) || kapitel == .karte }
    private var grund: Color { kapitel == .karte ? KP.sand : KP.tief }

    var body: some View {
        VStack(spacing: 0) {
            if !schreibt { kopf }
            MitAppleTerminen(automatisch: true) { quelle in
                seite(quelle)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            fuss
        }
        .background(grund.ignoresSafeArea())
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
                if neu.id == ausEinwurf { abgeschlossen(neu.id) }
                else { gespeichert = neu.id }
            }.modifier(NovaTinte())
        }
        .onAppear { sichtbar = true }
        .onDisappear { sichtbar = false }
        .onChange(of: nova.einwurf) { _, _ in
            notiz.termin = nil
            if !nova.einwurf.isEmpty { gespeichert = nil }
        }
        .task(id: gespeichert) {
            guard gespeichert != nil else { return }
            do { try await Task.sleep(for: .seconds(7)) } catch { return }
            gespeichert = nil
        }
        .task {
            if !nova.basisLaedt { await nova.auffrischen(automatisch: true) }
        }
    }

    private func seite(_ quelle: AppleUebersicht) -> some View {
        GeometryReader { geo in
            ScrollView {
                switch kapitel {
                case .jetzt:
                    VStack(spacing: 0) {
                        if !schreibt {
                            TimelineView(.everyMinute) { zeit in
                                KompassHorizont(datum: zeit.date, nacht: nacht, himmel: himmel,
                                                kompakt: geo.size.height < 545)
                            }
                        }
                        VStack(spacing: 14) {
                            Fokuskarte(editor: $editor, gespeichert: $gespeichert,
                                       sichtbar: sichtbar && phase == .active,
                                       planen: { notiz.heute = true; schreibt = true },
                                       waehlen: { filter = .eingang; wechseln(.tag) })
                            Tagesausblick(quelle: quelle)
                        }
                        .padding(.horizontal, 20).padding(.top, schreibt ? 14 : 4)
                        .frame(maxWidth: 608)
                    }
                case .tag:
                    Tageskapitel(filter: $filter, editor: $editor, quelle: quelle) { wechseln(.jetzt) }
                        .padding(.horizontal, 18).padding(.top, 16).frame(maxWidth: 620)
                case .sitzung:
                    Mitschrift(notiz: $notiz, editor: $editor, schreibt: schreibt, anfangen: { schreibt = true },
                               beenden: { wechseln(.jetzt) })
                        .padding(.horizontal, 22).frame(maxWidth: 620)
                case .karte:
                    Atlas(fortschritt: 1) {
                        filter = .gedanken
                        wechseln(.tag)
                    }.frame(maxWidth: 520)
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .contentMargins(.bottom, 14, for: .scrollContent)
            .id(kapitel)
        }
    }

    private func wechseln(_ neu: Kapitel) {
        schreibt = false
        if neu != kapitel {
            if nova.einwurf.isEmpty {
                notiz.projekt = nil
                notiz.termin = nil
                notiz.heute = false
            }
            if sitzung { notiz.mitschriftLeeren() }
            gespeichert = nil
        }
        withAnimation(ruhig ? nil : .easeOut(duration: 0.18)) { kapitel = neu }
    }

    private var kopf: some View {
        HStack(spacing: 3) {
            HStack(spacing: 5) {
                Kompass(fortschritt: 1, ziel: CGPoint(x: 19, y: 22), nacht: !hell)
                    .frame(width: 38, height: 44)
                Text("NOVA").font(.custom("DMSans-Bold", fixedSize: 16)).tracking(2.4)
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            NavigationLink(value: KompassZiel.eingang) {
                Image(systemName: "tray").frame(width: 44, height: 44)
            }.accessibilityLabel("Eingang öffnen").accessibilityIdentifier("start-eingang")
            NavigationLink(value: Bereich.haus) {
                KPSymbol.home.bild(20).frame(width: 44, height: 44)
            }.accessibilityLabel("Haussteuerung öffnen").accessibilityIdentifier("start-haus")
            NavigationLink(value: ChatEinstieg.text) {
                Image(systemName: "bubble.left").frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if !nova.chatEntwurf.isEmpty {
                            Circle().fill(hell ? KP.rost : KP.gold).frame(width: 8, height: 8).padding(5)
                        }
                    }
            }.accessibilityLabel(nova.chatEntwurf.isEmpty ? "Frag Nova" : "Chatentwurf öffnen")
                .accessibilityIdentifier("start-chat")
            Button(action: menue) {
                KPSymbol.menu.bild(18).frame(width: 44, height: 44)
                    .background((hell ? KP.wald : KP.creme).opacity(0.08), in: Circle())
            }.accessibilityLabel("Menü öffnen").accessibilityIdentifier("menue-oeffnen")
        }
        .font(.system(size: 19, weight: .medium))
        .foregroundStyle(hell ? KP.wald : KP.creme)
        .padding(.horizontal, 16).padding(.vertical, 4)
        .frame(maxWidth: 912)
        .frame(maxWidth: .infinity)
        .background((kapitel == .jetzt ? himmel : grund).ignoresSafeArea(edges: .top))
    }

    private var fuss: some View {
        VStack(spacing: 5) {
            KompassEingabe(notiz: $notiz, schreibt: $schreibt, gespeichert: gespeichert,
                           sitzung: sitzung, bearbeiten: { editor = $0 },
                           details: { a in schreibt = false; ausEinwurf = a.id; editor = a },
                           abgeschlossen: abgeschlossen)
            if !schreibt {
                HStack(spacing: 0) {
                    ForEach(Kapitel.allCases, id: \.self) { tab in
                        Button { wechseln(tab) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.bild).font(.system(size: 18, weight: .medium))
                                Text(tab.rawValue).font(KP.dm(12, fett: true))
                                    .minimumScaleFactor(0.75).lineLimit(schrift.isAccessibilitySize ? 2 : 1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 49)
                            .foregroundStyle(tab == kapitel ? KP.gold : KP.creme.opacity(0.78))
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(tab == kapitel ? .isSelected : [])
                        .accessibilityIdentifier("kompass-" + String(describing: tab))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 5)
        .frame(maxWidth: 616)
        .frame(maxWidth: .infinity)
        .background(KP.tief.ignoresSafeArea(edges: .bottom))
        .layoutPriority(1)
    }

    private func abgeschlossen(_ id: UUID) {
        notiz.gesichert(id, sitzung: sitzung)
        gespeichert = id
        nova.einwurf = ""
        nova.entwuerfeSichern()
        if !sitzung { schreibt = false }
    }
}
