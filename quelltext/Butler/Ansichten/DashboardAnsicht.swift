// Dashboard (Auftrag 023): Kacheln aus Glas mit dem, was schon echt ist. Termine der nächsten sieben Tage und offene
// Erinnerungen, nur lesend; Kontakte und Fotos nur als Anzahl. Jede Kachel fragt erst um Erlaubnis, wenn der Nutzer sie
// antippt. Keine Beispielwerte: Ohne Erlaubnis steht in der Kachel, was sie zeigen würde, sonst nichts.
// Das Hellblau kommt genau einmal vor: als Punkt am Termin, der als Nächstes beginnt.
import SwiftUI

struct DashboardAnsicht: View {
    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var daten: Geraetedaten
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Mass.abstand) {
                NavigationLink {
                    PrivatwahlAnsicht()
                } label: {
                    Label("Meine iCloud-Auswahl", systemImage: "calendar.badge.checkmark")
                        .frame(maxWidth: .infinity, alignment: .leading).padding().glas(bedienbar: true)
                }
                ErlaubnisKachel(art: .kalender, frage: "Termine zeigen", erklaert: true) {
                    kalender
                }
                ErlaubnisKachel(art: .erinnerungen, frage: "Erinnerungen zeigen", erklaert: true) {
                    erinnerungen
                }
                HStack(alignment: .top, spacing: Mass.abstand) {
                    ErlaubnisKachel(art: .kontakte, frage: "Zählen", erklaert: false) {
                        anzahl(daten.kontakte, eins: "Kontakt", viele: "Kontakte", auswahl: erlaubnisse.stand(.kontakte) == .auswahl)
                    }
                    ErlaubnisKachel(art: .fotos, frage: "Zählen", erklaert: false) {
                        anzahl(daten.fotos, eins: "Foto", viele: "Fotos", auswahl: erlaubnisse.stand(.fotos) == .auswahl)
                    }
                }
                Text("Weitere Kacheln kommen dazu, sobald die App mit Nova zu Hause verbunden ist.")
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
            }
            .padding(.horizontal, Mass.rand)
            .padding(.vertical, Mass.abstand)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(TiefblauGrund())
        .navigationTitle("Dashboard")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task {
            await daten.laden(erlaubnisse)
        }
        .onChange(of: erlaubnisse.alle) { _, _ in
            Task {
                await daten.laden(erlaubnisse)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .novaPrivatwahl)) { _ in
            Task { await daten.laden(erlaubnisse) }
        }
        .refreshable {
            await neuLesen()
        }
    }

    /// Nach unten ziehen liest alles neu.
    private func neuLesen() async {
        erlaubnisse.auffrischen()
        await daten.laden(erlaubnisse)
    }

    @ViewBuilder
    private var kalender: some View {
        if let termine = daten.termine {
            if termine.isEmpty {
                leer("Nichts in den nächsten sieben Tagen.")
            } else {
                let jetzt = Date()
                let gleich = Uebersicht.gleichDran(termine, jetzt: jetzt)
                ForEach(termine) { termin in
                    HStack(alignment: .top, spacing: 12) {
                        Circle()
                            .fill(termin.id == gleich ? farbe.akzent : Color.clear)
                            .frame(width: 8, height: 8)
                            .padding(.top, 7)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(termin.titel)
                                .font(.body)
                                .foregroundStyle(farbe.tinte)
                                .lineLimit(2)
                            Text(Uebersicht.wann(termin.beginn, ganztags: termin.ganztags, jetzt: jetzt, kalender: Calendar.current))
                                .font(.subheadline)
                                .foregroundStyle(farbe.tinte2)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(termin.id == gleich ? "Beginnt als Nächstes" : "")
                }
                rest(daten.termineGesamt)
            }
        } else {
            leer(Privatwahl.aktuell.kalender.isEmpty ? "Wähle zuerst deinen eigenen Kalender." : "Kalender noch nicht vollständig gelesen.")
        }
    }

    @ViewBuilder
    private var erinnerungen: some View {
        if let aufgaben = daten.aufgaben {
            if aufgaben.isEmpty {
                leer("Keine offenen Erinnerungen.")
            } else {
                let jetzt = Date()
                ForEach(aufgaben) { aufgabe in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "circle")
                            .font(.system(size: 15))
                            .foregroundStyle(farbe.tinte3)
                            .padding(.top, 3)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(aufgabe.titel)
                                .font(.body)
                                .foregroundStyle(farbe.tinte)
                                .lineLimit(2)
                            if let wann = Uebersicht.faellig(aufgabe.faellig, jetzt: jetzt, kalender: Calendar.current) {
                                Text(wann)
                                    .font(.subheadline)
                                    .foregroundStyle(farbe.tinte2)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                rest(daten.aufgabenGesamt)
            }
        } else {
            leer(Privatwahl.aktuell.listen.isEmpty ? "Wähle zuerst deine eigene Liste." : "Listen noch nicht vollständig gelesen.")
        }
    }

    @ViewBuilder
    private func anzahl(_ zaehlung: Zaehlung, eins: String, viele: String, auswahl: Bool) -> some View {
        switch zaehlung {
        case .offen:
            ProgressView()
        case .unlesbar:
            leer("Gerade nicht lesbar.")
        case .zahl(let zahl):
            VStack(alignment: .leading, spacing: 2) {
                Text(zahl.formatted(.number.locale(Locale(identifier: "de_DE"))))
                    .font(.largeTitle.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(farbe.tinte)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(auswahl ? "aus deiner Auswahl" : "auf diesem iPhone")
                    .font(.subheadline)
                    .foregroundStyle(farbe.tinte2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Uebersicht.anzahl(zahl, eins: eins, viele: viele) + (auswahl ? " aus deiner Auswahl" : ""))
        }
    }

    private func leer(_ satz: String) -> some View {
        Text(satz)
            .font(.body)
            .foregroundStyle(farbe.tinte2)
    }

    @ViewBuilder
    private func rest(_ gesamt: Int) -> some View {
        if let satz = Uebersicht.rest(gesamt: gesamt) {
            Text(satz)
                .font(.subheadline)
                .foregroundStyle(farbe.tinte2)
                .padding(.leading, 20)
        }
    }
}

/// Eine Glas-Kachel für genau eine Erlaubnis: Inhalt, wenn erlaubt; sonst die Frage oder der Weg zum Ändern.
struct ErlaubnisKachel<Inhalt: View>: View {
    let art: ErlaubnisArt
    /// Beschriftung des Knopfs, der um die Erlaubnis bittet. Sagt, was danach passiert.
    let frage: String
    /// Große Kacheln erklären vor der Frage in einem Satz, wozu.
    let erklaert: Bool
    @ViewBuilder let inhalt: () -> Inhalt

    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @EnvironmentObject private var daten: Geraetedaten
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }
    private var stand: ErlaubnisStand { erlaubnisse.stand(art) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(art.titel, systemImage: art.symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(farbe.tinte2)
            if stand.lesbar {
                inhalt()
            } else if stand == .offen {
                if erklaert {
                    Text(art.wozu)
                        .font(.body)
                        .foregroundStyle(farbe.tinte)
                }
                Button(frage) {
                    Task {
                        await erlaubnisse.fragen(art)
                        await daten.laden(erlaubnisse)
                    }
                }
                .buttonStyle(Hauptknopf())
                .accessibilityLabel("\(art.titel): \(frage)")
            } else {
                Text(stand.kurz + ".")
                    .font(.body)
                    .foregroundStyle(farbe.tinte)
                NavigationLink(value: art) {
                    Text("Ändern")
                        .font(.subheadline.weight(.semibold))
                        .underline()
                        .foregroundStyle(farbe.tinte)
                        .frame(minHeight: Mass.fingerziel, alignment: .leading)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glas()
    }
}

/// Der Hauptknopf: Fläche in Schriftfarbe, dunkle Schrift. Kein Farbknopf (Grundgerüst).
struct Hauptknopf: ButtonStyle {
    var breit = false
    @Environment(\.colorScheme) private var schema

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Tiefblau.fuer(schema).aufAktion)
            .padding(.horizontal, 18)
            .frame(maxWidth: breit ? .infinity : nil, minHeight: Mass.fingerziel)
            .background(Capsule().fill(Tiefblau.fuer(schema).aktion))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
