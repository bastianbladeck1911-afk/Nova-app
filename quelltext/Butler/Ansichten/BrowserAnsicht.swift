// Fernbedienung des Butler-Browsers am Mini-PC (Auftrag 037): Live-Bild, Tipp ins Bild, Text und Tasten.
// Der Start verlangt Face ID. Eingaben gehen einzeln an den Dienst; die App speichert nichts davon.
// Das Bild kommt nur, solange diese Seite offen ist und die App vorne ist.
import SwiftUI
import UIKit

/// Was unter der Adressleiste aufgeklappt ist: nichts, Text tippen oder Anmelden.
private enum Fenster { case zu, text, anmelden }

struct BrowserAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    @Environment(\.scenePhase) private var phase
    @State private var laeuft = false
    @State private var bild: BrowserBild?
    @State private var eingabe = ""
    @State private var adresse = ""
    @State private var benutzer = ""
    @State private var kennwort = ""
    @State private var anmeldeSeite = ""
    @State private var anmeldungLaeuft = false
    @State private var anmeldeHinweis = ""
    @State private var fenster: Fenster = .zu
    @State private var tabs: [BrowserTab] = []
    @State private var konten: KontenStand?
    @State private var getippt = 0

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier bedienst du den Browser am Mini-PC, zum Beispiel zum Anmelden bei einer Seite. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if !laeuft {
                    startblock
                } else {
                    sitzung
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
        .scrollDismissesKeyboard(.interactively)
        .background(TiefblauGrund())
        .navigationTitle("Browser")
        .toolbarBackground(.hidden, for: .navigationBar)
        .sensoryFeedback(.impact(weight: .light), trigger: getippt)
        .task(id: laeuft ? phase == .active : false) {
            guard laeuft, phase == .active else { return }
            var fehlversuche = 0
            var runde = 0
            while !Task.isCancelled {
                if runde % 3 == 0, let liste = await nova.browserTabs() { tabs = liste }
                runde += 1
                if let neu = await nova.browserBild() {
                    bild = neu
                    fehlversuche = 0
                } else {
                    fehlversuche += 1
                    if fehlversuche >= 3 {                // Sitzung abgelaufen oder Browser nicht erreichbar
                        laeuft = false
                        bild = nil
                        return
                    }
                }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
        }
        .onChange(of: phase) { _, neu in
            if neu != .active, laeuft {
                laeuft = false
                bild = nil
                Task { await nova.browserBeenden() }      // im Hintergrund bleibt keine Sitzung offen
            }
        }
        .onDisappear {
            if laeuft {
                laeuft = false
                bild = nil
                Task { await nova.browserBeenden() }
            }
        }
    }

    private var startblock: some View {
        VStack(alignment: .leading, spacing: 14) {
            kontenBlock
            Text("Hier siehst du den Browser am Mini-PC und kannst ihn bedienen, zum Beispiel um dich bei einer Seite anzumelden. Zum Start brauchst du Face ID. Nach zwei Minuten ohne Eingabe endet die Sitzung von selbst.")
                .font(.body)
                .foregroundStyle(farbe.tinte)
            Button {
                Task {
                    if await nova.browserStarten() {
                        laeuft = true
                    }
                }
            } label: {
                Text("Mit Face ID starten")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: Mass.fingerziel)
            }
            .buttonStyle(.plain)
            .modifier(Glas(form: RoundedRectangle(cornerRadius: 18, style: .continuous)))
        }
    }

    /// Wo bist du im Browser noch angemeldet? Der Mini-PC prüft das von selbst (nur tagsüber, nur die Adresse, nie Inhalte).
    private var kontenBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Konten im Browser")
                .font(.footnote.weight(.medium))
                .foregroundStyle(farbe.tinte2)
            if let konten {
                ForEach(konten.konten) { konto in
                    HStack(spacing: 10) {
                        Image(systemName: symbol(konto.status))
                            .foregroundStyle(farbe.tinte)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(konto.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(farbe.tinte)
                            Text(statusText(konto))
                                .font(.footnote)
                                .foregroundStyle(farbe.tinte2)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                }
                HStack(spacing: 8) {
                    knopf(konten.prueft ? "Prüft …" : "Jetzt prüfen", symbol: "arrow.clockwise") { kontenAktualisieren(jetzt: true) }
                }
                Text("Konto hinzufügen oder neu anmelden: Starte unten den Browser mit Face ID, tippe das Symbol mit dem Schlüssel und wähle die Seite. Das Kennwort holt deine Passwörter-App.")
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
            } else {
                Text("Der Stand wird geladen …")
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
            }
        }
        .task { kontenAktualisieren(jetzt: false) }
    }

    private func symbol(_ status: String) -> String {
        switch status {
        case "angemeldet": return "checkmark.circle.fill"
        case "abgemeldet": return "exclamationmark.circle"
        default: return "questionmark.circle"
        }
    }

    private func statusText(_ konto: Konto) -> String {
        let wann = konto.vor_minuten < 0 ? "" : (konto.vor_minuten < 60 ? " (vor \(konto.vor_minuten) Min.)" : " (vor \(konto.vor_minuten / 60) Std.)")
        switch konto.status {
        case "angemeldet": return "Angemeldet" + wann
        case "abgemeldet": return "Bitte neu anmelden" + wann
        case "unklar": return "Unklar, bitte im Browser ansehen" + wann
        default: return "Noch nicht geprüft"
        }
    }

    /// Holt den Stand; nach einer Prüfung auf Wunsch noch ein paar Mal nachsehen, bis sie fertig ist.
    private func kontenAktualisieren(jetzt: Bool) {
        Task {
            konten = await nova.kontenHolen(jetzt: jetzt)
            var runden = 0
            while konten?.prueft == true, runden < 12 {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                konten = await nova.kontenHolen(jetzt: false)
                runden += 1
            }
        }
    }

    // MARK: Sitzung. Von oben nach unten: Tabs, Adressleiste, Schnellwahl, Werkzeuge, aufgeklapptes Fenster, Bild.

    private var sitzung: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabStreifen
            adressleiste
            schnellwahl
            werkzeuge
            switch fenster {
            case .text: textFenster
            case .anmelden: anmeldeFenster
            case .zu: EmptyView()
            }
            if let bild {
                Text(bild.host.isEmpty ? bild.titel : bild.host)
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte2)
                    .lineLimit(1)
                seite(bild)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            }
            knopf("Sitzung beenden", symbol: "xmark") {
                laeuft = false
                bild = nil
                Task { await nova.browserBeenden() }
            }
        }
    }

    /// Offene Tabs nebeneinander zum Wischen: Tipp wechselt, Kreuz schließt (nie der letzte).
    private var tabStreifen: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tabs) { tab in
                    HStack(spacing: 4) {
                        Button {
                            Task {
                                _ = await nova.browserEingabe("tab_vor", x: tab.nr)
                                if let liste = await nova.browserTabs() { tabs = liste }
                            }
                        } label: {
                            Text(tab.host.isEmpty ? (tab.titel.isEmpty ? "Start" : tab.titel) : tab.host)
                                .font(.footnote.weight(tab.vorne ? .semibold : .regular))
                                .lineLimit(1)
                                .foregroundStyle(tab.vorne ? farbe.tinte : farbe.tinte2)
                                .padding(.leading, 12)
                                .frame(minHeight: Mass.fingerziel)
                        }
                        .buttonStyle(.plain)
                        if tabs.count > 1 {
                            Button {
                                Task {
                                    _ = await nova.browserEingabe("tab_zu", x: tab.nr)
                                    if let liste = await nova.browserTabs() { tabs = liste }
                                }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.footnote)
                                    .foregroundStyle(farbe.tinte2)
                                    .frame(width: 36, height: Mass.fingerziel)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Tab schließen")
                        } else {
                            Spacer().frame(width: 12)
                        }
                    }
                    .modifier(Glas(form: Capsule()))
                    .opacity(tab.vorne ? 1 : 0.75)
                }
            }
        }
    }

    /// Eine Leiste für alles: Name wie „GitHub“, Adresse oder Suchwort. „Öffnen“ lädt im aktuellen Tab, „+“ in einem neuen.
    private var adressleiste: some View {
        HStack(spacing: 8) {
            TextField("Suchen oder Seite, z. B. GitHub", text: $adresse, prompt: Text("Suchen oder Seite, z. B. GitHub"), axis: .horizontal)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.go)
                .onSubmit { oeffneAdresse(neu: false) }
                .padding(.horizontal, 14)
                .frame(minHeight: Mass.fingerziel)
                .modifier(Glas(form: Capsule()))
            symbolKnopf("arrow.right", "Öffnen") { oeffneAdresse(neu: false) }
            symbolKnopf("plus", "In neuem Tab öffnen") { oeffneAdresse(neu: true) }
        }
    }

    private var schnellwahl: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                schnell("GitHub")
                schnell("Apple")
                schnell("Home Assistant")
                schnell("App Store Connect")
                schnell("iCloud")
                schnell("Google")
            }
        }
    }

    private func schnell(_ name: String) -> some View {
        Button { neuerTab(name) } label: {
            Text(name)
                .font(.footnote.weight(.medium))
                .foregroundStyle(farbe.tinte)
                .padding(.horizontal, 14)
                .frame(minHeight: Mass.fingerziel)
        }
        .buttonStyle(.plain)
        .modifier(Glas(form: Capsule()))
    }

    /// Eine Reihe mit Symbolen: Bild bewegen, Tasten, und die beiden Fenster „Text“ und „Anmelden“.
    private var werkzeuge: some View {
        HStack(spacing: 8) {
            symbolKnopf("chevron.up", "Nach oben") { Task { _ = await nova.browserEingabe("scroll", y: 250) } }
            symbolKnopf("chevron.down", "Nach unten") { Task { _ = await nova.browserEingabe("scroll", y: 750) } }
            symbolKnopf("return", "Eingabetaste") { Task { _ = await nova.browserEingabe("taste", taste: "Enter") } }
            symbolKnopf("arrow.right.to.line", "Tabulator") { Task { _ = await nova.browserEingabe("taste", taste: "Tab") } }
            symbolKnopf("delete.left", "Zeichen löschen") { Task { _ = await nova.browserEingabe("taste", taste: "Backspace") } }
            symbolKnopf("keyboard", "Text tippen") { fenster = (fenster == .text) ? .zu : .text }
            symbolKnopf("person.badge.key", "Anmelden") { fensterAnmelden() }
        }
    }

    private var textFenster: some View {
        HStack(spacing: 8) {
            TextField("Text für das Feld im Bild", text: $eingabe, prompt: Text("Text für das Feld im Bild"), axis: .horizontal)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.send)
                .onSubmit { sendeText() }
                .padding(.horizontal, 14)
                .frame(minHeight: Mass.fingerziel)
                .modifier(Glas(form: Capsule()))
            symbolKnopf("paperplane", "Senden") { sendeText() }
        }
    }

    /// Anmelden in zwei Schritten. Erst eine Seite: eine neue per Name, oder „diese Seite“ (die gerade vorne steht,
    /// auch nachdem du im Bild auf „Login“ getippt hast). Dann die Zugangsdaten aus der Passwörter-App (Face ID); sind
    /// beide Felder gefüllt, geht es von selbst. Nichts wird gemerkt.
    private var anmeldeFenster: some View {
        VStack(alignment: .leading, spacing: 10) {
            if anmeldeSeite.isEmpty {
                Text("Auf welcher Seite willst du dich anmelden?")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(farbe.tinte)
                knopf("Diese Seite (vorne im Bild)", symbol: "checkmark.circle") { anmeldungStarten("") }
                HStack(spacing: 8) {
                    TextField("Oder eine andere, z. B. GitHub", text: $adresse, prompt: Text("Oder eine andere, z. B. GitHub"), axis: .horizontal)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .submitLabel(.go)
                        .onSubmit { anmeldungStarten(adresse) }
                        .padding(.horizontal, 14)
                        .frame(minHeight: Mass.fingerziel)
                        .modifier(Glas(form: Capsule()))
                    symbolKnopf("arrow.right", "Seite öffnen und anmelden") { anmeldungStarten(adresse) }
                }
            } else {
                Text("Anmeldung auf \(anmeldeSeite). Tippe in „Benutzername“ und wähle über der Tastatur den Eintrag, der zu \(anmeldeSeite) gehört, nicht den einer anderen Seite. Nach Face ID trägt der Mini-PC beides ein und drückt die Eingabetaste.")
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte)
                TextField("Benutzername", text: $benutzer, prompt: Text("Benutzername"), axis: .horizontal)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: Capsule()))
                    .onChange(of: benutzer) { alt, neu in if neu.count - alt.count >= 3 { anmeldungAbsenden() } }
                SecureField("Kennwort", text: $kennwort, prompt: Text("Kennwort"))
                    .textContentType(.password)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: Capsule()))
                    .onChange(of: kennwort) { alt, neu in if neu.count - alt.count >= 3 { anmeldungAbsenden() } }
                HStack(spacing: 8) {
                    knopf("Eintragen", symbol: "key") { anmeldungAbsenden() }
                    knopf("Abbrechen", symbol: "xmark") { anmeldungEnde() }
                }
            }
            if !anmeldeHinweis.isEmpty {
                Text(anmeldeHinweis)
                    .font(.footnote)
                    .foregroundStyle(farbe.tinte)
            }
        }
    }

    private func fensterAnmelden() {
        if fenster == .anmelden {
            anmeldungEnde()
            fenster = .zu
        } else {
            anmeldeHinweis = ""
            fenster = .anmelden
        }
    }

    /// Leerer Name: die vordere Seite. Sonst öffnet der Dienst die Seite in einem neuen Tab.
    private func anmeldungStarten(_ roh: String) {
        let name = roh.trimmingCharacters(in: .whitespacesAndNewlines)
        adresse = ""
        anmeldeHinweis = ""
        Task {
            if let host = await nova.browserAnmeldeStart(String(name.prefix(300))) {
                anmeldeSeite = host
                if let liste = await nova.browserTabs() { tabs = liste }
            } else {
                anmeldeHinweis = name.isEmpty
                    ? "Die vordere Seite lässt sich so nicht nutzen. Öffne im Bild zuerst die Seite, bei der du dich anmelden willst."
                    : "Dazu kenne ich keine Anmeldeseite. Schreibe zum Beispiel GitHub oder eine Adresse mit .de oder .com."
            }
        }
    }

    /// Sendet von selbst, wenn ein Feld auf einmal mit mehreren Zeichen gefüllt wird (so füllt die Passwörter-App) und das
    /// andere schon voll ist, sonst erst auf den Knopf. So geht von Hand getippt nie ein halbes Kennwort raus.
    private func anmeldungAbsenden() {
        guard !anmeldungLaeuft, !benutzer.isEmpty, !kennwort.isEmpty else { return }
        anmeldungLaeuft = true
        let b = String(benutzer.prefix(300)), k = String(kennwort.prefix(300))
        benutzer = ""
        kennwort = ""
        Task {
            let ergebnis = await nova.browserAnmelden(benutzer: b, kennwort: k)
            anmeldungLaeuft = false
            guard let ergebnis else {
                anmeldeHinweis = "Das hat nicht geklappt. Nichts wurde gespeichert. Versuche es noch einmal."
                return
            }
            if ergebnis.eingetragen {
                anmeldeHinweis = ""
                anmeldeSeite = ""
                fenster = .zu
            } else if ergebnis.warum == "kein_feld" {
                // Es wurde nichts getippt; die Seite bleibt gewählt, du kannst im Bild weitergehen und es noch einmal versuchen.
                anmeldeHinweis = "Auf dieser Seite gibt es noch kein Eingabefeld. Tippe im Bild auf „Anmelden“ oder „Login“, bis Benutzername und Kennwort zu sehen sind, und trage dann noch einmal ein."
            } else if ergebnis.warum == "falsche_seite" {
                anmeldeSeite = ""
                anmeldeHinweis = "Die Seite hat gewechselt. Aus Sicherheitsgründen habe ich nichts eingetragen. Wähle die Seite bitte neu."
            } else {
                anmeldeSeite = ""
                anmeldeHinweis = "Das Kennwortfeld ist nicht erschienen. Wähle die Seite bitte neu und versuche es noch einmal."
            }
        }
    }

    private func anmeldungEnde() {
        benutzer = ""
        kennwort = ""
        anmeldeSeite = ""
        anmeldeHinweis = ""
        anmeldungLaeuft = false
    }

    /// Ein Name wie „GitHub“ oder eine Adresse; der Dienst macht daraus die Seite (und prüft sie).
    private func neuerTab(_ name: String) {
        Task {
            _ = await nova.browserEingabe("tab_neu", text: name)
            if let liste = await nova.browserTabs() { tabs = liste }
        }
    }

    /// Das Bild; ein Tipp darauf klickt an der entsprechenden Stelle im Browser.
    private func seite(_ bild: BrowserBild) -> some View {
        Color.clear
            .aspectRatio(CGFloat(max(bild.verhaeltnis, 0.2)), contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let breite = geo.size.width
                    let hoehe = geo.size.height
                    Group {
                        if let daten = Data(base64Encoded: bild.bild), let ui = UIImage(data: daten) {
                            Image(uiImage: ui)
                                .resizable()
                                .frame(width: breite, height: hoehe)
                        } else {
                            Text("Das Bild ließ sich nicht lesen.")
                                .font(.footnote)
                        }
                    }
                    .gesture(DragGesture(minimumDistance: 0).onEnded { zug in
                        guard breite > 0, hoehe > 0 else { return }
                        let x = Int((zug.location.x / breite * 1000).rounded())
                        let y = Int((zug.location.y / hoehe * 1000).rounded())
                        guard (0...1000).contains(x), (0...1000).contains(y) else { return }
                        getippt += 1
                        Task { _ = await nova.browserEingabe("klick", x: x, y: y) }
                    })
                }
            }
    }

    /// Ein Name wie „GitHub“, eine Adresse oder ein Suchwort; der Dienst macht daraus die Seite. Der Browser prüft sie noch einmal.
    private func oeffneAdresse(neu: Bool) {
        let name = adresse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        adresse = ""
        if neu {
            neuerTab(String(name.prefix(300)))
        } else {
            Task { _ = await nova.browserEingabe("gehe", text: String(name.prefix(300))) }
        }
    }

    private func sendeText() {
        let text = String(eingabe.prefix(300))
        guard !text.isEmpty else { return }
        eingabe = ""
        Task { _ = await nova.browserEingabe("text", text: text) }
    }

    private func symbolKnopf(_ symbol: String, _ beschreibung: String, tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: symbol)
                .foregroundStyle(farbe.tinte)
                .frame(maxWidth: .infinity)
                .frame(minHeight: Mass.fingerziel)
        }
        .buttonStyle(.plain)
        .modifier(Glas(form: Capsule()))
        .accessibilityLabel(beschreibung)
    }

    private func knopf(_ titel: String, symbol: String, tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(titel).font(.footnote.weight(.medium))
            }
            .foregroundStyle(farbe.tinte)
            .frame(maxWidth: .infinity)
            .frame(minHeight: Mass.fingerziel)
        }
        .buttonStyle(.plain)
        .modifier(Glas(form: Capsule()))
    }
}
