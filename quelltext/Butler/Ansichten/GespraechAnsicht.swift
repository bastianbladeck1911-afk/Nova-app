// Startseite (Auftrag 025): oben der Menüknopf, darunter Gruß, offene Fragen und das Gespräch mit Nova, unten die
// Chatzeile mit Mikrofon. Eigene Beiträge stehen rechts auf einer Fläche, Novas Antworten links als reiner Text.
// Antworten werden nie als Verweis, Bild oder Formatierung gedeutet: Alles Angezeigte ist nur Text.
// Der Verlauf liegt auf dem Mini-PC. Die App lädt ihn beim Öffnen und speichert ihn nicht.
import SwiftUI

struct GespraechAnsicht: View {
    let menueOeffnen: () -> Void
    var zeigtMorgen = true
    var einstieg: ChatEinstieg?
    @State private var begonnen = false
    @State private var ablage: Tagesaufgabe?
    @State private var gemerkt = false
    @EnvironmentObject private var mappe: Tagesmappe

    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var sprecher: Sprecher
    @EnvironmentObject private var zuhoerer: Zuhoerer
    private var eingabe: Binding<String> {
        Binding(get: { nova.chatEntwurf }, set: { nova.chatEntwurf = $0 })
    }
    @State private var vorlesen = false
    @State private var neueFrage = false
    @State private var neuGesprochen = false
    @State private var vorlage: ChatPruefung?
    @State private var zumOrdnen = false
    @AppStorage(AppAblauf.morgen.schluessel) private var morgenAn = true
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var schema
    @FocusState private var tippt: Bool

    private static let ende = "ende"
    private static let karten = "karten"
    private var farbe: Tiefblau { .fuer(schema) }

    private var kannMerken: Bool {
        mappe.bereit && !nova.chatUngeklaert && !nova.nachAbbruchGeaendert &&
        nova.unterwegs == nil && !zuhoerer.hoert && !zuhoerer.wartet &&
        !nova.chatEntwurf.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        nova.chatEntwurf.count <= 160
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { rolle in
                ScrollView {
                    VStack(alignment: .leading, spacing: Mass.abstand) {
                        gruss
                        if !nova.gekoppelt {
                            VerbindenHinweis(satz: "Damit Nova antworten kann, muss die App einmal mit Nova zu Hause verbunden werden.")
                        }
                        if nova.gespraech.mehrAeltere {
                            Button("Ältere Beiträge zeigen") {
                                Task {
                                    await nova.aeltereLaden()
                                }
                            }
                            .font(KP.dm(13,fett: true))
                            .foregroundStyle(farbe.tinte2)
                            .frame(maxWidth: .infinity, minHeight: Mass.fingerziel)
                        }
                        ForEach(nova.gespraech.beitraege) { beitrag in
                            if beitrag.vonNova {
                                antwort(beitrag.text)
                            } else {
                                eigener(beitrag.text)
                            }
                        }
                        if let unterwegs = nova.unterwegs {
                            eigener(unterwegs)
                                .opacity(0.6)
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Nova denkt nach …")
                                    .font(KP.dm(15))
                                    .foregroundStyle(farbe.tinte2)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if !nova.fragen.isEmpty || !nova.auftragsliste.sichtbar.isEmpty {
                            // Sprungziel für „Ansehen“ im Startblatt. Unsichtbar, ohne Inhalt.
                            Color.clear.frame(height: 1).id(GespraechAnsicht.karten).accessibilityHidden(true)
                        }
                        ForEach(nova.fragen) { frage in
                            FrageKarte(frage: frage)
                                .disabled(nova.offeneAntworten.contains(frage.kennung))
                        }
                        if !nova.offeneAntworten.isEmpty {
                            Text("Eine Antwort ist unbestätigt. Ich sende sie nicht erneut.").font(KP.dm(13))
                            Button("Offene Fragen prüfen") { Task { await nova.auffrischen() } }
                        }
                        if !nova.weggelegt.isEmpty || nova.auftragsliste.hatVerborgene {
                            Button {
                                nova.kartenZurueckholen()
                            } label: {
                                Label("Weggelegte Fragen zurückholen", systemImage: "tray.and.arrow.up")
                                    .font(KP.dm(15)).frame(minHeight: 44)
                            }.accessibilityIdentifier("karten-zurueck")
                        }
                        if let vorschlag = nova.vorschlag {
                            VorschlagKarte(vorschlag: vorschlag)
                        }
                        if let hinweis = nova.umstellungOffen(vordergrund: phase == .active) {
                            UmstellungsKarte(hinweis: hinweis)
                        }
                        ForEach(nova.auftragsliste.sichtbar, id: \.nummer) { karte in
                            AuftragKarteAnsicht(karte: karte)
                                .disabled(nova.auftragsliste.gesperrt(karte))
                        }
                        if !nova.auftragsliste.hinweis.isEmpty {
                            Text(nova.auftragsliste.hinweis).font(KP.dm(13))
                        }
                        if nova.auftragsliste.wartet {
                            Button("Auftragsstand prüfen") { Task { await nova.auffrischen() } }
                        }
                        if !nova.lokaleAntwort.isEmpty { Text(nova.lokaleAntwort) }
                        if let b = nova.buch, b.offen {
                            Text(b.hinweis).font(KP.dm(13))
                            Button("Abgleich prüfen") { Task { await nova.abgleichen() } }
                        }
                        if let meldung = nova.meldung {
                            Text(meldung)
                                .font(KP.dm(13))
                                .foregroundStyle(farbe.tinte2)
                        }
                        if !nova.schreibHinweis.isEmpty {
                            Text(nova.schreibHinweis).font(KP.dm(13)).foregroundStyle(farbe.tinte2)
                        }
                        if morgenAn && zeigtMorgen {
                            MorgenKarte(entscheidungZeigen: {
                                withAnimation { rolle.scrollTo(GespraechAnsicht.karten, anchor: .top) }
                            })
                        }
                        Color.clear
                            .frame(height: 1)
                            .id(GespraechAnsicht.ende)
                    }
                    .padding(.horizontal, Mass.rand)
                    .padding(.top, 24)
                    .padding(.bottom, Mass.abstand)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .clipped()
                .onAppear {
                    guard !begonnen, let einstieg else { return }
                    begonnen = true
                    if einstieg == .text { tippt = true }
                    if einstieg == .karten { rolle.scrollTo(GespraechAnsicht.karten, anchor: .top) }
                }
                .scrollDismissesKeyboard(.interactively)
                // Wischen von links nach rechts öffnet das Seitenmenü (034). Schräges Scrollen zählt nicht.
                .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { zug in
                    let weg = zug.translation
                    if weg.width > 70 && abs(weg.height) < weg.width * 0.6 {
                        tippt = false
                        menueOeffnen()
                    }
                })
                .onChange(of: nova.gespraech.beitraege.last?.nr) { _, _ in
                    nachUnten(rolle)
                }
                .onChange(of: nova.lokaleAntwort) { _, text in
                    if !text.isEmpty { nachUnten(rolle) }
                }
                .onChange(of: nova.unterwegs) { _, offen in
                    if offen == nil && vorlesen {
                        vorlesen = false
                        if phase == .active, Morgenblick.offen(Date()), nova.meldung == nil, !zuhoerer.hoert,
                           let letzte = nova.gespraech.beitraege.last, letzte.vonNova {
                            sprecher.liesAntwort(letzte, mit: nova)
                        }
                    }
                    nachUnten(rolle)
                }
                .onChange(of: nova.vorschlag) { _, _ in
                    nachUnten(rolle)
                }
                .onChange(of: nova.auftragskarte) { _, _ in
                    nachUnten(rolle)
                }
                .onChange(of: nova.fragen.count) { _, _ in
                    nachUnten(rolle)
                }
                .onChange(of: tippt) { _, offen in            // Tastatur auf: die neueste Nachricht bleibt sichtbar
                    guard offen else { return }
                    Task {
                        try? await Task.sleep(nanoseconds: 350_000_000)       // erst wenn die Tastatur steht
                        nachUnten(rolle)
                    }
                }
            }
            Divider()
            VStack(spacing: 0) {
                if nova.basis?.eingeschraenkt != true && nova.basis != nil && !zuhoerer.hoert {
                    HStack(spacing: 14) {
                        if kannMerken {
                            Button {
                                sprecher.stopp()
                                tippt = false
                                ablage = Tagesaufgabe(titel: nova.chatEntwurf)
                            } label: {
                                Label("Festhalten", systemImage: "tray.and.arrow.down")
                            }.accessibilityIdentifier("chat-merken")
                        } else if gemerkt && nova.chatEntwurf.isEmpty {
                            NavigationLink { TagesplanAnsicht() } label: {
                                Label("In Mein Tag gespeichert", systemImage: "checkmark.circle")
                            }
                        } else {
                            NavigationLink(value: GedankenZiel.ordnen) {
                            Label("Gedanken ordnen", systemImage: "list.bullet.indent")
                        }
                            .accessibilityIdentifier("gedanken-ordnen")
                        }
                        if sprecher.spricht {
                            Button("Stopp") { sprecher.stopp() }
                        } else if !nova.lokaleAntwort.isEmpty && sprecher.wahl != "aus" {
                            Button("Vorlesen") { sprecher.lies(nova.lokaleAntwort, mit:nova, nurLokal:true) }
                        } else if let letzte = nova.gespraech.beitraege.last, letzte.vonNova, sprecher.wahl != "aus" {
                            Button("Vorlesen") { sprecher.liesAntwort(letzte, mit: nova) }
                        }
                    }
                    .font(KP.dm(15,fett: true))
                    .frame(minHeight: Mass.fingerziel)
                    if !sprecher.hinweis.isEmpty { Text(sprecher.hinweis).font(KP.dm(13)) }
                }
                if nova.nurSortieren && nova.basis != nil {
                    Text("Bis zum Server-Update sortiere ich nur deine Gedanken.")
                        .accessibilityIdentifier("gedanken-hinweis")
                        .font(KP.dm(13)).foregroundStyle(farbe.tinte2).padding(.horizontal, 18)
                }
                if nova.chatUngeklaert && !nova.nurSortieren {
                    VStack(alignment: .leading, spacing: 4) {
                        if nova.antwortGefunden {
                            Text("Im Verlauf steht eine passende Antwort. Dein Text ist noch hier.")
                            Button("Entwurf abschließen") { nova.chatAbschliessen() }
                        } else {
                            Text("Dein Text bleibt hier. Nach einem Neustart kann die Antwort fehlen. Eine geänderte Frage sende ich erst nach deinem Ja.")
                            Button("Nach der Antwort sehen") { Task { await nova.auffrischen() } }
                        }
                    }.font(KP.dm(15)).padding(.horizontal, 16)
                }
                Chatzeile(tippt: $tippt, bereit: nova.gekoppelt && nova.unterwegs == nil && !nova.basisLaedt && !nova.chatUngeklaert,
                          text: eingabe, gedanken: nova.nurSortieren, mikrofonStart: einstieg == .mikrofon) { text, gesprochen in
                    sprecher.stopp()
                    if nova.nurSortieren {
                        tippt = false
                        zumOrdnen = nova.zumSortieren(text, gesprochen: gesprochen)
                        return false
                    }
                    if nova.nachAbbruchGeaendert {
                        neuGesprochen = gesprochen
                        vorlage = ChatPruefung(text: text, nach: 0)
                        neueFrage = true
                        return false
                    }
                    let angenommen = nova.senden(text, gesprochen: gesprochen)
                    if angenommen { nachEingabe(gesprochen) }
                    return false   // Erst die bestätigte Antwort leert den Entwurf.
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
        .background(TiefblauGrund())
        .alert("Als neue Frage senden?", isPresented: $neueFrage) {
            Button("Neue Frage senden") {
                guard phase == .active, vorlage?.betrifft(nova.chatEntwurf) == true,
                      nova.nachAbbruchGeaendert else { return }
                if nova.senden(nova.chatEntwurf, gesprochen: neuGesprochen, nachAbbruch: true) {
                    nachEingabe(neuGesprochen)
                }
                vorlage = nil
            }
            Button("Abbrechen", role: .cancel) { vorlage = nil }
        } message: {
            Text("Deine vorige Frage könnte schon angekommen sein. Möchtest du den geänderten Text als neue Frage senden?")
        }
        .sheet(item: $ablage) { entwurf in
            Tageseditor(aufgabe: entwurf) { _ in
                guard kannMerken, nova.chatEntwurf == entwurf.titel else { return }
                nova.chatEntwurf = ""
                gemerkt = true
                _ = nova.entwuerfeSichern()
            }
        }
        .onChange(of: nova.chatEntwurf) { _, neu in if !neu.isEmpty { gemerkt = false } }
        .navigationDestination(isPresented: $zumOrdnen) {
            GedankenAnsicht(ausChat: true)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    tippt = false
                    menueOeffnen()
                } label: {
                    Image(systemName: "line.3.horizontal")
                }
                .accessibilityLabel("Menü öffnen")
                .accessibilityIdentifier("menue-oeffnen")
            }
            ToolbarItem(placement: .principal) {
                Text("N.O.V.A.")
                    .font(KP.titel(23)).tracking(-0.8)
                    .foregroundStyle(farbe.tinte2)
                    .accessibilityLabel("Nova")
            }
        }
        .onDisappear {
            vorlesen = false
            sprecher.stopp()
        }
        .task {
            await nova.auffrischen(automatisch: true)
        }
        .onChange(of: phase) { _, neu in
            if neu != .active { vorlage = nil; neueFrage = false; vorlesen = false }
        }
    }

    private func nachEingabe(_ gesprochen: Bool) {
        vorlesen = gesprochen && Morgenblick.offen(Date())
        if !nova.lokaleAntwort.isEmpty {
            if vorlesen && phase == .active { sprecher.lies(nova.lokaleAntwort, mit:nova, nurLokal:true) }
            vorlesen = false
        }
    }

    private func nachUnten(_ rolle: ScrollViewProxy) {
        withAnimation(.novaHerein) {
            rolle.scrollTo(GespraechAnsicht.ende, anchor: .bottom)
        }
    }

    private var gruss: some View {
        let jetzt = Date()
        let stunde = Calendar.current.component(.hour, from: jetzt)
        let datum = jetzt.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "de_DE")))
        return VStack(alignment: .leading, spacing: 6) {
            Text(Tageszeit.gruss(stunde: stunde))
                .font(KP.titel(34))
                .foregroundStyle(farbe.tinte)
            Text(datum)
                .font(KP.titel(21))
                .foregroundStyle(farbe.tinte2)
        }
        .padding(.bottom, 8)
    }

    /// Ein eigener Beitrag: rechts, auf fester Fläche (kein Glas im Inhalt).
    private func eigener(_ text: String) -> some View {
        Text(verbatim: text)
            .font(KP.dm(17))
            .foregroundStyle(farbe.tinte)
            .textSelection(.enabled)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(farbe.flaeche))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 48)
            .accessibilityLabel("Du: \(text)")
    }

    /// Novas Antwort: links, ohne Fläche, wie ein Satz auf der Seite. „verbatim“: nichts darin wird gedeutet.
    private func antwort(_ text: String) -> some View {
        Text(verbatim: text)
            .font(KP.dm(17))
            .foregroundStyle(farbe.tinte)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, 32)
            .accessibilityLabel("Nova: \(text)")
    }
}
