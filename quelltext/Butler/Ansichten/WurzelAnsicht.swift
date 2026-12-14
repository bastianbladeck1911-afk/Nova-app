// Wurzel der Oberfläche (Auftrag 023): Startseite mit Gespräch, darüber das Seitenmenü, dahinter die vier Bereiche.
// Hier leben die drei gemeinsamen Helfer: Erlaubnisse, Zuhörer, Gerätedaten. Gemerkt wird nur die Wahl „Aussehen“.
import SwiftUI

struct WurzelAnsicht: View {
    @StateObject private var erlaubnisse = Erlaubnisse()
    @StateObject private var zuhoerer = Zuhoerer()
    @StateObject private var daten = Geraetedaten()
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
        .preferredColorScheme(schema)
        .onChange(of: phase) { _, neu in
            if neu == .active {
                erlaubnisse.auffrischen()      // der Nutzer kann in den iPhone-Einstellungen etwas geändert haben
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
        case .projekte, .haus:
            NochNichtVerbundenAnsicht(bereich: bereich)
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
            Label("Noch nicht verbunden", systemImage: bereich.symbol)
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
