// Verbindung mit Nova zu Hause (Auftrag 025): einmal koppeln, danach nur noch der Stand.
// Ablauf: Am Mini-PC wird das Koppeln gestartet. Mit Monitor zeigt er ein Bild, das die App scannt. Ohne Monitor
// zeigt er einen einmaligen Text, den du kopierst und hier über den Einfüge-Knopf des iPhones einfügst. Die App legt
// zwei Schlüssel im Chip des iPhones an, meldet sich an und zeigt sechs Ziffern, die sie selbst gerechnet hat. Diese
// Ziffern tippst du am Mini-PC ein. Stimmen sie, zeigt der Mini-PC ein kurzes Fertig-Wort, das du hier eintippst.
// Erst mit dem richtigen Wort gilt die Verbindung (Fund F1): Die App vergleicht es bei sich und zeigt es nie an.
// In der App wird kein Passwort eingegeben und keines gespeichert.
// Die Kamera läuft nur, solange hier gescannt wird. Kein Bild wird aufgenommen oder gespeichert.
// Die Zwischenablage liest die App nie von selbst: Nur dein Tipp auf „Einfügen“ gibt ihr den Text. Danach leert sie
// die Zwischenablage, damit der einmalige Text nicht liegen bleibt.
import SwiftUI
import Vision
import VisionKit

struct KoppelAnsicht: View {
    @ObservedObject private var mitteilungen = Mitteilungen.gemeinsam
    @EnvironmentObject private var nova: Nova
    @EnvironmentObject private var erlaubnisse: Erlaubnisse
    @Environment(\.colorScheme) private var schema
    @State private var heimWLAN = false
    @State private var scannt = false
    @State private var meldetAn = false
    @State private var trennenFragen = false
    @State private var wort = ""
    @State private var prueft = false
    @FocusState private var tipptWort: Bool

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                switch nova.stand {
                case .wartetAufBestaetigung(let zeichen):
                    warten(zeichen)
                case .verbunden, .nichtErreichbar:
                    verbunden
                case .nichtGekoppelt, .abgelehnt:
                    if nova.ruhend {
                        absatz("Auf diesem iPhone ist noch eine Verbindung gespeichert, die diese App-Version nicht nutzen kann. Sie bleibt unberührt, bis du sie trennst. Erst danach kannst du neu koppeln.")
                        trennknopf
                    } else {
                        koppeln
                    }
                }
                if let meldung = nova.meldung {
                    Text(meldung)
                        .font(.footnote)
                        .foregroundStyle(farbe.tinte2)
                }
            }
            .padding(.horizontal, Mass.rand)
            .padding(.vertical, Mass.abstand)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(TiefblauGrund())
        .navigationTitle("Verbindung")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    // MARK: Noch nicht gekoppelt

    @ViewBuilder
    private var koppeln: some View {
        if case .abgelehnt(let grund) = nova.stand {
            absatz(grund.satz)
        }
        absatz("So verbindest du die App mit Nova zu Hause. Das geht nur, wenn jemand am Mini-PC sitzt.")
        VStack(alignment: .leading, spacing: 12) {
            schritt(1, "Am Mini-PC das Koppeln starten. Er zeigt ein Bild oder, ohne Monitor, einen Text.")
            schritt(2, "Das Bild hier scannen oder den Text kopieren und hier einfügen. Beides gilt 5 Minuten und nur einmal.")
            schritt(3, "Die sechs Ziffern, die dann hier stehen, am Mini-PC eintippen.")
            schritt(4, "Das Fertig-Wort, das der Mini-PC danach zeigt, hier eintippen.")
        }
        #if HEIMWLAN_PROBE
        Toggle("Direkt im Heim-WLAN koppeln", isOn: $heimWLAN)
            .disabled(scannt || meldetAn)
        #endif
        if scannt {
            if Scanner.verfuegbar {
                Scanner { text in
                    gefunden(text)
                }
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous))
                .accessibilityLabel("Kamera zum Scannen des Bildes")
            } else {
                absatz("Die Kamera lässt sich gerade nicht benutzen.")
            }
        } else if meldetAn {
            HStack(spacing: 10) {
                ProgressView()
                absatz("Melde dieses iPhone an …")
            }
        } else if erlaubnisse.stand(.kamera) == .abgelehnt || erlaubnisse.stand(.kamera) == .gesperrt {
            absatz("Die Kamera ist nicht erlaubt.")
            NavigationLink(value: ErlaubnisArt.kamera) {
                Text("Ändern")
                    .font(.subheadline.weight(.semibold))
                    .underline()
                    .foregroundStyle(farbe.tinte)
                    .frame(minHeight: Mass.fingerziel, alignment: .leading)
            }
        } else {
            Button("Bild scannen") {
                Task {
                    if erlaubnisse.stand(.kamera) == .offen {
                        await erlaubnisse.fragen(.kamera)
                    }
                    scannt = erlaubnisse.stand(.kamera) == .erlaubt
                }
            }
            .buttonStyle(Hauptknopf(breit: true))
        }
        if !scannt && !meldetAn {
            absatz("Ohne Monitor: den Text vom Mini-PC kopieren und hier einfügen.")
            PasteButton(payloadType: String.self) { texte in
                Task { @MainActor in
                    eingefuegt(texte)
                }
            }
            .frame(minHeight: Mass.fingerziel)
            .accessibilityLabel("Koppeltext einfügen")
        }
        absatz(heimWLAN ? "Nur im Heim-WLAN mit dem eigenen Nova-Server koppeln. Der Zugriff auf das lokale Netzwerk wird benötigt." : "Tailscale muss auf dem iPhone an sein.")
        absatz("Bild und Text bitte nie fotografieren, weiterschicken oder woanders einfügen.")
    }

    /// Du hast auf „Einfügen“ getippt. War es ein Koppeltext (auch ein kaputter), wird die Zwischenablage geleert.
    private func eingefuegt(_ texte: [String]) {
        guard !meldetAn, let text = texte.first(where: { Koppelbild.istKoppeltext($0) }) else {
            nova.meldung = "Das ist kein Koppeltext. Kopiere den Text, den der Mini-PC beim Koppeln zeigt."
            return
        }
        Zwischenablage.leeren()
        guard let bild = Koppelbild.auswahl(text, heimWLAN: heimWLAN) else {
            nova.meldung = "Der Koppeltext ist unvollständig. Bitte am Mini-PC neu starten und den ganzen Text kopieren."
            return
        }
        anmelden(bild)
    }

    private func gefunden(_ text: String) {
        guard scannt, !meldetAn, let bild = Koppelbild.auswahl(text, heimWLAN: heimWLAN) else { return }      // alles andere ist kein Koppelbild
        anmelden(bild)
    }

    private func anmelden(_ bild: Koppelbild) {
        scannt = false
        meldetAn = true
        Task {
            await nova.koppeln(bild)
            meldetAn = false
        }
    }

    // MARK: Prüfzeichen und Fertig-Wort

    private func warten(_ zeichen: String) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            absatz("Deine sechs Ziffern:")
            Text(Pruefzeichen.lesbar(zeichen))
                .font(.system(size: 52, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(farbe.tinte)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .glas()
                .accessibilityLabel("Sechs Ziffern: \(zeichen.map { String($0) }.joined(separator: " "))")
            VStack(alignment: .leading, spacing: 12) {
                schritt(1, "Tippe genau diese Ziffern am Mini-PC ein. Er zeigt sie nicht an.")
                schritt(2, "Stimmen sie, zeigt der Mini-PC ein Fertig-Wort mit sechs Buchstaben. Tippe es hier ein.")
            }
            TextField("Fertig-Wort", text: $wort, prompt: Text("Fertig-Wort").foregroundStyle(farbe.tinte2), axis: .horizontal)
                .focused($tipptWort)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit {
                    verbinden()
                }
                .font(.title2.weight(.semibold))
                .foregroundStyle(farbe.tinte)
                .padding(.horizontal, 20)
                .frame(minHeight: Mass.knopf)
                .glas(ecke: Mass.knopf / 2)
                .disabled(prueft)
                .accessibilityHint("Sechs Buchstaben vom Mini-PC")
            Button("Verbinden") {
                verbinden()
            }
            .buttonStyle(Hauptknopf(breit: true))
            .disabled(prueft || !Koppelversuch.vollstaendig(wort))
            .opacity(Koppelversuch.vollstaendig(wort) ? 1 : 0.5)
            absatz("Nimmt der Mini-PC die Ziffern nicht an oder die App das Wort nicht, obwohl du richtig getippt hast, brich ab: Dann stimmt etwas mit der Verbindung nicht.")
            Button("Abbrechen") {
                wort = ""
                nova.koppelnAbbrechen()
            }
            .buttonStyle(Nebenknopf())
        }
        .task {
            await nova.aufVerwerfenAchten()
        }
    }

    /// Du hast das Fertig-Wort eingetippt. Ob es stimmt, rechnet die App selbst (Dienste/Nova.swift).
    private func verbinden() {
        guard !prueft, Koppelversuch.vollstaendig(wort) else { return }
        prueft = true
        tipptWort = false
        Task {
            if await !nova.fertigwortPruefen(wort) {
                tipptWort = true
            }
            wort = ""
            prueft = false
        }
    }

    // MARK: Verbunden

    @ViewBuilder
    private var verbunden: some View {
        Label(nova.stand.satz, systemImage: nova.stand == .verbunden ? "checkmark.circle" : "wifi.slash")
            .font(.body)
            .foregroundStyle(farbe.tinte)
        absatz("Die App redet nur mit Nova auf deinem Mini-PC, über dein privates Netz. In der App liegt kein Passwort. Die Schlüssel liegen im geschützten Chip dieses iPhones.")
        if mitteilungen.erlaubt {
            if mitteilungen.fehlgeschlagen {
                absatz("Das iPhone konnte Mitteilungen nicht anmelden.")
            } else if mitteilungen.kennung == nil {
                absatz("Auf dem iPhone erlaubt. Die Anmeldung steht noch aus.")
            } else {
                absatz(nova.pushStatus)
            }
            Button("Anmeldung erneut prüfen") {
                Task {
                    let vorher = mitteilungen.kennung
                    await mitteilungen.pruefen()
                    if let vorher, mitteilungen.kennung == vorher { await nova.pushAnmelden(vorher) }
                }
            }
        } else if mitteilungen.abgelehnt {
            absatz("Mitteilungen sind aus. Du kannst sie in den Einstellungen des iPhones bei Nova erlauben.")
        } else {
            Button("Mitteilungen einschalten") {
                Task {
                    await mitteilungen.einschalten()
                }
            }
            .buttonStyle(Hauptknopf(breit: true))
        }
        if nova.stand == .nichtErreichbar {
            Button("Noch einmal versuchen") {
                Task {
                    await nova.auffrischen()
                }
            }
            .buttonStyle(Hauptknopf(breit: true))
        }
        trennknopf
    }

    /// Trennen fragt immer nach. Liegt noch etwas nur auf dem iPhone, steht das vor der Entscheidung da.
    @ViewBuilder
    private var trennknopf: some View {
        if trennenFragen {
            absatz(nova.trennWarnung ?? "Wirklich trennen? Danach musst du am Mini-PC neu koppeln.")
            HStack(spacing: 12) {
                Button(nova.trennWarnung == nil ? "Ja, trennen" : "Trotzdem trennen") {
                    Task {
                        await nova.trennen(trotzAusstehend: true)   // meldet vorher die Mitteilungen ab
                        trennenFragen = false
                    }
                }
                .buttonStyle(Hauptknopf(breit: true))
                Button("Abbrechen") {
                    trennenFragen = false
                }
                .buttonStyle(Nebenknopf())
            }
        } else {
            Button("Verbindung trennen") {
                trennenFragen = true
            }
            .buttonStyle(Nebenknopf())
        }
    }

    // MARK: Kleinteile

    private func absatz(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .foregroundStyle(farbe.tinte2)
    }

    private func schritt(_ nummer: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(nummer).")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(farbe.tinte)
                .frame(width: 22, alignment: .leading)
            Text(text)
                .font(.body)
                .foregroundStyle(farbe.tinte)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Die Kamera des iPhones als Scanner für das Bild am Monitor. Sie meldet nur den Text aus einem Bild-Code;
/// was damit geschieht, entscheidet die Seite. UNGEPRÜFT: Diese Aufrufe sind das Wissen des Planers über Apple.
struct Scanner: UIViewControllerRepresentable {
    let gefunden: (String) -> Void

    @MainActor static var verfuegbar: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    func makeCoordinator() -> Helfer {
        Helfer(gefunden: gefunden)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                                recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Helfer) {
        scanner.stopScanning()
    }

    final class Helfer: NSObject, DataScannerViewControllerDelegate {
        private let gefunden: (String) -> Void

        init(gefunden: @escaping (String) -> Void) {
            self.gefunden = gefunden
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for fund in addedItems {
                if case .barcode(let code) = fund, let text = code.payloadStringValue {
                    gefunden(text)
                }
            }
        }
    }
}
