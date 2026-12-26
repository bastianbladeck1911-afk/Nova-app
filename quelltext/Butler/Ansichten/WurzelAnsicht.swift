// Wurzel der Oberfläche (Auftrag 023, 025): Startseite mit Gespräch, darüber das Seitenmenü, dahinter die vier Bereiche.
// Hier leben die vier gemeinsamen Helfer: Erlaubnisse, Zuhörer, Gerätedaten und die Verbindung zu Nova.
// Gemerkt wird die Wahl „Aussehen“ und (im Schlüsselbund des iPhones) die Kopplung.
import SwiftUI
import EventKit
import Combine

struct WurzelAnsicht: View {
    @StateObject private var erlaubnisse = Erlaubnisse()
    @StateObject private var zuhoerer = Zuhoerer()
    @StateObject private var sprecher = Sprecher()
    @AppStorage("NovaStimme") private var stimmwahl = "mann"
    @StateObject private var daten = Geraetedaten()
    #if DEBUG && APP_TESTS && targetEnvironment(simulator)
    @StateObject private var nova = simulatorStart()
    #else
    @StateObject private var nova = Nova()
    #endif
    @StateObject private var mappe = Tagesmappe()
    @StateObject private var wache = Verbindungswache()
    @ObservedObject private var mitteilungen = Mitteilungen.gemeinsam
    @AppStorage(Aussehen.merkname) private var aussehen = Aussehen.automatisch.rawValue
    @Environment(\.scenePhase) private var phase
    @State private var weg = NavigationPath()
    @State private var menueOffen = false
    @State private var entscheidung: EntscheidungsHinweis?

    var body: some View {
        ZStack {
            // Der Weg kommt aus Nova.wurzelweg (dort geprüft). Der Umstellungshinweis steht nur hinter einer
            // Authentifizierung: in der lokalen Aufgabenansicht und im Gespräch, nie in der Anmeldung.
            switch nova.wurzelweg {
            case .lokaleAufgaben:
                LokaleAufgabenAnsicht()
            case .anmelden:
                AnmeldenAnsicht()
            case .gespraech:
                NavigationStack(path: $weg) {
                    Group {
                        if nova.gekoppelt, let basis = nova.basis, !basis.sitzung.isEmpty {
                            KompassStart(menue: { menueOffen = true })
                        } else if !nova.gekoppelt {
                            GespraechAnsicht(menueOeffnen: { menueOffen = true })
                        } else {
                            AnmeldenAnsicht()
                        }
                    }
                        .navigationDestination(for: ChatEinstieg.self) { einstieg in
                            GespraechAnsicht(menueOeffnen: { menueOffen = true }, einstieg: einstieg)
                        }
                        .navigationDestination(for: Bereich.self) { bereich in
                            seite(bereich)
                        }
                        .navigationDestination(for: ErlaubnisArt.self) { art in
                            ErlaubnisAnsicht(art: art)
                        }
                        .navigationDestination(for: Ziel.self) { _ in
                            KoppelAnsicht()
                        }
                        .navigationDestination(for: GedankenZiel.self) { _ in
                            GedankenAnsicht()
                        }
                        .navigationDestination(for: MeineSeite.self) { seite in
                            FundamentAnsicht(seite: seite)
                        }
                }
                Seitenmenue(offen: $menueOffen) { bereich in
                    menueOffen = false
                    weg.append(bereich)
                }
            }
            if phase != .active {
                KP.tief.ignoresSafeArea().transition(.identity)
            }
        }
        .background(Szenenschutz())
        .modifier(GeraeteAufruf(nova: nova, weg: $weg, menue: $menueOffen))
        .task { await KompassBilder.gemeinsam.vorbereiten() }
        .font(KP.dm())
        .safeAreaInset(edge: .top, spacing: 0) {
            if nova.laeuftAb && phase == .active {
                Text("Du wirst in weniger als einer Minute abgemeldet.")
                    .font(KP.dm(13)).padding(10)
            }
        }
        .task(id: nova.basis != nil) { await nova.pruefeLaufzeit() }
        .onChange(of: nova.basis != nil) { _, offen in
            if !offen {
                entscheidung = nil
                daten.auswahlZuruecksetzen()
                mappe.schliessen()
                sprecher.stopp()
                zuhoerer.abbrechen()
                weg = NavigationPath()
                menueOffen = false
            } else {
                mappe.laden()
                Task {
                    if let kennung = mitteilungen.kennung { await nova.pushAnmelden(kennung) }
                    if nova.basis != nil { await nova.tagesblickSenden() }
                }
            }
        }
        // Runde 7: Der Plan „Mein Tag“ ist auch nach der lokalen Öffnung mit Face ID offen (ohne Nova-Server).
        // Wechselt die lokale Öffnung in die Anmeldung, bleibt der Zugang offen und der Block oben lädt neu.
        .onChange(of: Tageszugang.planOffen(angemeldet: nova.basis != nil, lokalGeoeffnet: nova.nurAufgaben)) { _, offen in
            if !offen {
                mappe.schliessen()
            } else if !mappe.bereit {
                mappe.laden()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            daten.auswahlZuruecksetzen()
            sprecher.stopp()
            if phase == .active { Task { await nova.tagesblickSenden() } }
        }
        .modifier(NovaTinte())
        .environmentObject(erlaubnisse)
        .environmentObject(zuhoerer)
        .environmentObject(sprecher)
        .onChange(of: stimmwahl, initial: true) { _, neu in sprecher.wahl = neu }
        .environmentObject(daten)
        .environmentObject(mappe)
        .environmentObject(wache)
        .task(id: nova.schrift) {
            guard nova.basis != nil else { return }
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            if !Task.isCancelled { nova.entwuerfeSichern() }
        }
        .onChange(of: wache.verbunden) { _, da in
            if da == false { nova.netzVerloren() }
        }
        .onChange(of: wache.zurueck) { _, _ in
            guard phase == .active else { return }
            Task {
                guard phase == .active else { return }
                await nova.netzZurueck()
            }
        }
        .task(id: phase == .active && nova.basis != nil && wache.verbunden == true && mappe.bereit) {
            guard phase == .active, nova.basis != nil, wache.verbunden == true, mappe.bereit else { return }
            while !Task.isCancelled {
                if case .nichtErreichbar = nova.stand {
                    await nova.auffrischen()
                    if case .verbunden = nova.stand { await nova.tagesblickSenden() }
                }
                guard !Task.isCancelled, nova.basis != nil else { return }
                await mappe.weiter(nova)
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
            }
        }
        .task(id: nova.basis != nil && !nova.basisLaedt ? mitteilungen.zuOeffnen : nil) {
            guard nova.basis != nil, !nova.basisLaedt, let weg = mitteilungen.zuOeffnen else { return }
            await nova.auffrischen()
            guard !Task.isCancelled, nova.basis != nil, mitteilungen.zuOeffnen == weg else { return }
            mitteilungen.zuOeffnen = nil
            entscheidung = weg
        }
        .sheet(item: $entscheidung) { weg in
            NavigationStack {
                ScrollView {
                    if let k = nova.karteAusHinweis(weg) {
                        if nova.auftragsliste.sichtbar.contains(k) {
                            AuftragKarteAnsicht(karte:k).padding()
                        } else {
                            Button("Offene Karten wieder anzeigen") { nova.kartenZurueckholen() }
                        }
                    } else {
                        Text("Keine eindeutig offene Freigabe. Bitte prüfe den Stand im Gespräch.").padding()
                    }
                }
                .navigationTitle("Auftrag prüfen")
                .toolbar { Button("Schließen") { entscheidung = nil } }
            }.environmentObject(nova)
        }
        .environmentObject(nova)
        .task {
            nova.nachTrennen = { Mitteilungen.gemeinsam.abmelden() }
            await mitteilungen.pruefen(gekoppelt: nova.mitteilungenMoeglich)
        }
        .onChange(of: nova.mitteilungenMoeglich) { _, moeglich in
            // Getrennt oder vom Nova-Server abgewiesen: bei iOS abmelden. Neu gekoppelt: wieder anmelden.
            if !moeglich { mitteilungen.abmelden() }
            Task { await mitteilungen.pruefen(gekoppelt: moeglich) }
        }
        .onChange(of: mitteilungen.kennung) { _, kennung in
            guard let kennung else { nova.pushZuruecksetzen(); return }
            Task { await nova.pushAnmelden(kennung) }
        }
        .onChange(of: nova.basisLaedt) { _, laedt in
            if !laedt && nova.basis != nil && nova.buch?.offen == true {
                Task { await nova.abgleichen() }
            }
        }
        .preferredColorScheme(schema)
        .onChange(of: phase) { _, neu in
            if neu == .active {
                erlaubnisse.auffrischen()
                Task { await mitteilungen.pruefen(gekoppelt: nova.mitteilungenMoeglich) }
                guard nova.gekoppelt, nova.basis != nil else { return }
                Task {
                    await nova.auffrischen(automatisch: true)
                    await nova.tagesblickSenden()
                }
            } else {
                if nova.basis != nil { nova.entwuerfeSichern() }
                if neu == .background && nova.gekoppelt {
                    entscheidung = nil
                    nova.sperren(beimNaechstenOeffnen: true)
                    weg = NavigationPath()
                    menueOffen = false
                }
                sprecher.stopp()
                zuhoerer.abbrechen()           // im Hintergrund wird nie zugehört
            }
        }
    }

    @ViewBuilder
    private func seite(_ bereich: Bereich) -> some View {
        switch bereich {
        case .dashboard:
            DashboardAnsicht()
        case .einstellungen:
            EinstellungenAnsicht()
        case .haus:
            HausAnsicht()
        case .projekte:
            Projektuebersicht()
        case .browser:
            BrowserAnsicht()
        case .labor:
            LaborAnsicht()
        case .hintergrund:
            HintergrundAnsicht()
        }
    }

    /// „Automatisch“ folgt dem iPhone.
    private var schema: ColorScheme? {
        switch Aussehen(rawValue: aussehen) ?? .automatisch {
        case .automatisch: return nil
        case .hell: return .light
        case .dunkel: return .dark
        }
    }
}

/// Bedienelemente des iPhones (Zurück-Pfeil, Auswahl) bekommen die Schriftfarbe statt des üblichen Blaus.
struct NovaTinte: ViewModifier {
    @Environment(\.colorScheme) private var schema

    func body(content: Content) -> some View {
        content.tint(Tiefblau.fuer(schema).tinte)
    }
}

/// Bereiche, die erst mit der Verbindung nach Hause Inhalt bekommen: ein ehrlicher Satz, keine Beispiele.
struct NochNichtVerbundenAnsicht: View {
    let bereich: Bereich

    var body: some View {
        ContentUnavailableView {
            Label("Kommt noch", systemImage: bereich.symbol)
        } description: {
            Text(bereich.nochNichtVerbunden ?? "")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TiefblauGrund())
        .navigationTitle(bereich.titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}
