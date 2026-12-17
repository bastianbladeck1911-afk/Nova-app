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
    @StateObject private var nova = Nova()
    @StateObject private var mappe = Tagesmappe()
    @StateObject private var wache = Verbindungswache()
    @AppStorage(AppAblauf.abgleich.schluessel) private var abgleichAktiv = true
    @ObservedObject private var mitteilungen = Mitteilungen.gemeinsam
    @AppStorage(Aussehen.merkname) private var aussehen = Aussehen.automatisch.rawValue
    @Environment(\.scenePhase) private var phase
    @State private var weg = NavigationPath()
    @State private var menueOffen = false

    var body: some View {
        ZStack {
            if nova.gekoppelt && nova.basis == nil {
                AnmeldenAnsicht()
            } else {
                NavigationStack(path: $weg) {
                    GespraechAnsicht(menueOeffnen: { menueOffen = true })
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
            if phase != .active { TiefblauGrund() }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if nova.laeuftAb && phase == .active {
                Text("Du wirst in weniger als einer Minute abgemeldet.")
                    .font(.footnote).padding(10)
            }
        }
        .task(id: nova.basis != nil) { await nova.pruefeLaufzeit() }
        .onChange(of: nova.basis != nil) { _, offen in
            if !offen {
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
        .onChange(of: abgleichAktiv) { _, an in
            if !an { UserDefaults.standard.set(true, forKey: "Nova.LeerungOffen") }
            if phase == .active { Task { await nova.tagesblickSenden() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            if phase == .active { Task { await nova.tagesblickSenden() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .debounce(for: .seconds(2), scheduler: RunLoop.main)) { _ in
            if phase == .active && nova.basis != nil {
                Task { await nova.tagesblickSenden() }
            }
        }
        .task(id: phase == .active && nova.basis != nil) {
            guard phase == .active && nova.basis != nil else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(600)) } catch { return }
                await nova.tagesblickSenden()
            }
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
        .onChange(of: wache.zurueck) { _, _ in
            guard phase == .active, nova.basis != nil else { return }
            Task {
                // Nur lesend oder eine ersetzbare Übersicht. Keine Aktionen erneut senden.
                await nova.auffrischen()
                guard phase == .active, nova.basis != nil else { return }
                await nova.tagesblickSenden()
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
        .environmentObject(nova)
        .task {
            await mitteilungen.pruefen()
        }
        .onChange(of: mitteilungen.kennung) { _, kennung in
            guard let kennung else { return }
            Task { await nova.pushAnmelden(kennung) }
        }
        .preferredColorScheme(schema)
        .onChange(of: phase) { _, neu in
            if neu == .active {
                erlaubnisse.auffrischen()      // der Nutzer kann in den iPhone-Einstellungen etwas geändert haben
                guard !nova.gekoppelt || nova.basis != nil else { return }
                Task {
                    await nova.auffrischen()   // Verlauf und offene Fragen frisch vom Mini-PC
                    await nova.tagesblickSenden()
                }
            } else {
                if nova.basis != nil { nova.entwuerfeSichern() }
                if neu == .background && nova.gekoppelt {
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
            ProjekteAnsicht()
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
