// Fernbedienung des Butler-Browsers am Mini-PC (Auftrag 037): Live-Bild, Tipp ins Bild, wenige Tasten, Seiten öffnen.
// Runde 3: Es gibt kein Feld mehr, das Text in die Seite tippt (siehe BrowserSchutz). Das einzige Textfeld ist die Leiste.
// Der Start verlangt Face ID. Eingaben gehen einzeln an den Dienst; die App speichert nichts davon.
// Das Bild kommt nur, solange diese Seite offen ist und die App vorne ist.
import SwiftUI
import UIKit

struct BrowserAnsicht: View {
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    @Environment(\.scenePhase) private var phase
    @State private var laeuft = false
    @State private var bild: BrowserBild?
    @State private var adresse = ""
    @State private var textHinweisOffen = false
    @State private var tabs: [BrowserTab] = []
    @State private var konten: KontenStand?
    @State private var getippt = 0

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Verbinde zuerst dieses iPhone mit dem Nova-Server.")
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
                adresse = ""
                textHinweisOffen = false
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
            Text("Du bedienst den Browser nach Face ID: ansehen, ins Bild tippen, blättern, Seiten öffnen. Text in Felder der Seite tippt die Fernbedienung nicht. Nach zwei Minuten ohne Eingabe endet die Sitzung.")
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
                Text("Melde dich nur direkt am Rechner an. Gib in Nova keine Zugangsdaten ein.")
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
        case "abgemeldet": return "Am Rechner anmelden" + wann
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

    // MARK: Sitzung. Von oben nach unten: Tabs, Adressleiste, Schnellwahl, Werkzeuge, Hinweis zum Text, Bild.

    private var sitzung: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabStreifen
            adressleiste
            schnellwahl
            werkzeuge
            if textHinweisOffen { textHinweis }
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
                .textContentType(.URL)                     // kein Vorschlag von Kennwörtern durch iOS
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .accessibilityHint(BrowserSchutz.leisteHinweis)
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

    /// Navigation. Das Tastatursymbol tippt nichts mehr; es erklärt, warum, und was stattdessen geht.
    private var werkzeuge: some View {
        HStack(spacing: 8) {
            symbolKnopf("chevron.up", "Nach oben") { Task { _ = await nova.browserEingabe("scroll", y: 250) } }
            symbolKnopf("chevron.down", "Nach unten") { Task { _ = await nova.browserEingabe("scroll", y: 750) } }
            symbolKnopf("return", "Eingabetaste") { Task { _ = await nova.browserEingabe("taste", taste: "Enter") } }
            symbolKnopf("arrow.right.to.line", "Tabulator") { Task { _ = await nova.browserEingabe("taste", taste: "Tab") } }
            symbolKnopf("delete.left", "Zeichen löschen") { Task { _ = await nova.browserEingabe("taste", taste: "Backspace") } }
            symbolKnopf("keyboard", "Text tippen ist abgeschaltet. Erklärung zeigen") { textHinweisOffen.toggle() }
        }
    }

    /// Kein Eingabefeld: nur die Erklärung. Was abgeschaltet ist, warum, und der Weg, der bleibt.
    private var textHinweis: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Text tippen ist abgeschaltet", systemImage: "keyboard")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(farbe.tinte)
            Text(BrowserSchutz.textAus)
                .font(.footnote)
                .foregroundStyle(farbe.tinte)
            Text(BrowserSchutz.textWeg)
                .font(.footnote)
                .foregroundStyle(farbe.tinte2)
            Text(BrowserSchutz.leisteHinweis)
                .font(.footnote)
                .foregroundStyle(farbe.tinte2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
        .accessibilityElement(children: .combine)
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
