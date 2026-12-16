// Wurzel der Oberfläche (Auftrag 023, 025): Startseite mit Gespräch, darüber das Seitenmenü, dahinter die vier Bereiche.
// Hier leben die vier gemeinsamen Helfer: Erlaubnisse, Zuhörer, Gerätedaten und die Verbindung zu Nova.
// Gemerkt wird die Wahl „Aussehen“ und (im Schlüsselbund des iPhones) die Kopplung.
import SwiftUI

struct WurzelAnsicht: View {
    @StateObject private var erlaubnisse = Erlaubnisse()
    @StateObject private var zuhoerer = Zuhoerer()
    @StateObject private var daten = Geraetedaten()
    @StateObject private var nova = Nova()
    @ObservedObject private var mitteilungen = Mitteilungen.gemeinsam
    @AppStorage(Aussehen.merkname) private var aussehen = Aussehen.automatisch.rawValue
    @Environment(\.scenePhase) private var phase
    @State private var weg = NavigationPath()
    @State private var menueOffen = false

    var body: some View {
        ZStack {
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
            }
            Seitenmenue(offen: $menueOffen) { bereich in
                menueOffen = false
                weg.append(bereich)
            }
        }
        .modifier(NovaTinte())
        .environmentObject(erlaubnisse)
        .environmentObject(zuhoerer)
        .environmentObject(daten)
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
                Task {
                    await nova.auffrischen()   // Verlauf und offene Fragen frisch vom Mini-PC
                    await nova.tagesblickSenden()
                }
            } else {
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
