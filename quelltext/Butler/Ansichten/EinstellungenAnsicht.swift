// Einstellungen (Auftrag 023, 025): schlicht wie am iPhone, eine Liste mit Unterseiten.
// Echt sind: die Verbindung zu Nova zu Hause, die Wahl „Aussehen“ und je Erlaubnis eine Seite mit Stand,
// Zweck, Grenze und dem Weg, sie zurückzunehmen. Die Stimme lässt sich umstellen und direkt anhören.
import SwiftUI
import UIKit

struct EinstellungenAnsicht: View {
    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var sprecher: Sprecher
    @AppStorage("NovaStimme") private var stimmwahl = "mann"
    @AppStorage(Aussehen.merkname) private var aussehen = Aussehen.automatisch.rawValue
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    private var verbindungsstand: String {
        guard nova.gekoppelt else { return "Nicht verbunden" }
        if nova.stand == .nichtErreichbar { return "Nicht erreichbar" }
        return nova.basis != nil && nova.stand == .verbunden ? "Verbunden" : "Nicht bestätigt"
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let nummer = info?["CFBundleShortVersionString"] as? String ?? "–"
        let bau = info?["CFBundleVersion"] as? String ?? "–"
        return "\(nummer) (\(bau))"
    }

    var body: some View {
        List {
            Section {
                NavigationLink(value: Ziel.verbindung) {
                    LabeledContent {
                        Text(verbindungsstand).font(KP.dm(15,fett: true))
                    } label: {
                        Label("Nova zu Hause", systemImage: "house")
                    }
                }
                .accessibilityIdentifier("verbindung-anzeigen")
            } header: {
                Text("Verbindung")
                    .textCase(nil)
            }
            .listRowBackground(farbe.flaeche)

            if let stand = nova.basis, stand.eingeschraenkt == true {
                Section {
                    Text(stand.hinweis)
                    Button("Abmelden und erneut versuchen") { nova.sperren() }
                } header: {
                    Text("Mein Nova").textCase(nil)
                }.listRowBackground(farbe.flaeche)
            } else if nova.basis != nil {
                Section {
                    NavigationLink { TageshinweiseAnsicht() } label: {
                        Label("An Aufgaben erinnern", systemImage: "bell")
                    }
                    .accessibilityIdentifier("tageshinweise-oeffnen")
                    ForEach(MeineSeite.allCases.filter { $0 != .ki }) { seite in
                        NavigationLink(value: seite) {
                            LabeledContent {
                                if seite == .aufgaben {
                                    Text(nova.aufgabenstand?.aufSeite(seite) ?? "Stand prüfen").font(KP.dm(15))
                                }
                            } label: {
                                Label(seite.titel, systemImage: seite.bild)
                            }
                        }
                    }
                    Button("Abmelden") { nova.sperren() }
                } header: {
                    Text("Mein Nova").textCase(nil)
                }
                .listRowBackground(farbe.flaeche)
            }

            Section("Mini-PC") {
                NavigationLink(value: Bereich.browser) { Label("Browser fernsteuern", systemImage: "safari") }
                NavigationLink(value: Bereich.hintergrund) { Label("Hintergrundaufgaben", systemImage: "gearshape.2") }
                NavigationLink { ProjekteAnsicht() } label: { Label("Nova-Status", systemImage: "waveform.path.ecg") }
            }.listRowBackground(farbe.flaeche)

            Section {
                Picker("Stimme", selection: $stimmwahl) {
                    Text("Cedar · KI von OpenAI").tag("cedar")
                    Text("Männlich").tag("mann")
                    Text("Weiblich").tag("frau")
                    Text("iPhone-Stimme").tag("system")
                    Text("Aus").tag("aus")
                }
                if stimmwahl != "aus" {
                    Button(sprecher.spricht ? "Stopp" : "Stimme anhören") {
                        if sprecher.spricht { sprecher.stopp() }
                        else {
                            sprecher.wahl = stimmwahl
                            sprecher.lies("Hallo, hier ist Nova. Lass uns mit einer Sache anfangen.", mit: nova)
                        }
                    }
                    if !sprecher.hinweis.isEmpty { Text(sprecher.hinweis) }
                }
            } header: {
                Text("Vorlesen").textCase(nil)
            } footer: {
                if stimmwahl == "cedar" {
                    Text("Cedar ist eine KI-Stimme von OpenAI. OpenAI erhält den Vorlesetext. Darin können persönliche Angaben stehen. Bei knappem Guthaben übernimmt die iPhone-Stimme. Im Lautlosmodus bleibt es still.")
                } else {
                    Text("Bei gesprochenen Fragen liest Nova die Antwort vor. Im Lautlosmodus bleibt es still. Mit „Aus“ schaltest du das Vorlesen ab.")
                }
            }
            .listRowBackground(farbe.flaeche)
            .onDisappear { sprecher.stopp() }

            Section {
                Picker("Aussehen", selection: $aussehen) {
                    ForEach(Aussehen.allCases) { wahl in
                        Text(wahl.titel).tag(wahl.rawValue)
                    }
                }
            }
            .listRowBackground(farbe.flaeche)

            Section {
                ForEach(ErlaubnisArt.allCases) { art in
                    NavigationLink(value: art) {
                        LabeledContent {
                            Text(erlaubnisse.stand(art).kurz)
                        } label: {
                            Label(art.titel, systemImage: art.symbol)
                        }
                    }
                }
            } header: {
                Text("Was Nova auf diesem iPhone darf")
                    .textCase(nil)
            } footer: {
                Text("Nova fragt erst, wenn du eine Funktion zum ersten Mal benutzt. Jede Erlaubnis kannst du jederzeit zurücknehmen.")
            }
            .listRowBackground(farbe.flaeche)

            if let stand = nova.basis, stand.eingeschraenkt != true {
                Section {
                    NavigationLink(value: MeineSeite.ki) {
                        Label("KI ausprobieren", systemImage: "text.bubble")
                    }
                } header: {
                    Text("Testbereich").textCase(nil)
                } footer: {
                    Text("Diese Probeläufe ändern deinen Chat nicht.")
                }
                .listRowBackground(farbe.flaeche)
            }

            Section {
                LabeledContent("Version", value: version)
            } footer: {
                Text("Die App redet nur mit Nova auf deinem Mini-PC, über dein privates Netz. Kontakte und Fotos bleiben auf deinem iPhone. Termine und Erinnerungen gehen nur an Nova und die KI, wenn du danach fragst.")
            }
            .listRowBackground(farbe.flaeche)
        }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .foregroundStyle(farbe.tinte)
        .navigationTitle("Einstellungen")
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

/// Eine Erlaubnis im Einzelnen: Stand, wozu, was Nova damit nicht tut, und wie der Nutzer sie zurücknimmt.
struct ErlaubnisAnsicht: View {
    let art: ErlaubnisArt

    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @Environment(\.openURL) private var oeffnen
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }
    private var stand: ErlaubnisStand { erlaubnisse.stand(art) }

    var body: some View {
        List {
            Section {
                LabeledContent("Stand", value: stand.kurz)
            }
            .listRowBackground(farbe.flaeche)

            Section {
                Text(art.wozu)
                Text(art.grenze)
            } header: {
                Text("Wozu")
                    .textCase(nil)
            }
            .listRowBackground(farbe.flaeche)

            Section {
                if stand == .offen {
                    Button("\(art.titel) erlauben") {
                        Task {
                            await erlaubnisse.fragen(art)
                        }
                    }
                    .buttonStyle(Hauptknopf(breit: true))
                } else {
                    Button("In den iPhone-Einstellungen ändern") {
                        einstellungenOeffnen()
                    }
                    .buttonStyle(Hauptknopf(breit: true))
                }
            } footer: {
                Text(fussnote)
                    .padding(.top, 8)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        .scrollContentBackground(.hidden)
        .background(TiefblauGrund())
        .foregroundStyle(farbe.tinte)
        .navigationTitle(art.titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private var fussnote: String {
        switch stand {
        case .offen:
            return "Das iPhone fragt dich gleich selbst. Du kannst auch Nein sagen; dann bleibt diese Funktion aus."
        case .gesperrt:
            return "Das iPhone selbst verbietet diesen Zugriff, zum Beispiel über die Bildschirmzeit. Ändern kannst du das nur dort."
        case .erlaubt, .auswahl, .abgelehnt:
            return art.zuruecknehmen
        }
    }

    /// Öffnet die Seite der App in den Einstellungen des iPhones. Das ist keine Netzadresse, sondern ein Sprung im Gerät.
    private func einstellungenOeffnen() {
        if let ziel = URL(string: UIApplication.openSettingsURLString) { oeffnen(ziel) }
    }
}
