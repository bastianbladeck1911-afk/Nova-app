// Fernbedienung des Butler-Browsers am Mini-PC (Auftrag 037): Live-Bild, Tipp ins Bild, Text und Tasten.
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
    @State private var eingabe = ""
    @State private var adresse = ""
    @State private var neueAdresse = ""
    @State private var benutzer = ""
    @State private var kennwort = ""
    @State private var tabs: [BrowserTab] = []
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

    private var sitzung: some View {
        VStack(alignment: .leading, spacing: 12) {
            tabBlock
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
            HStack(spacing: 10) {
                TextField("Seite öffnen, z. B. GitHub", text: $adresse, prompt: Text("Seite öffnen, z. B. GitHub"), axis: .horizontal)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.go)
                    .onSubmit { oeffneAdresse() }
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                knopf("Öffnen", symbol: "arrow.up.right.square") { oeffneAdresse() }
            }
            HStack(spacing: 10) {
                TextField("Text eingeben", text: $eingabe, prompt: Text("Text eingeben"), axis: .horizontal)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.send)
                    .onSubmit { sendeText() }
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                knopf("Senden", symbol: "paperplane") { sendeText() }
            }
            anmeldeBlock
            HStack(spacing: 10) {
                knopf("Eingabe", symbol: "return") { Task { _ = await nova.browserEingabe("taste", taste: "Enter") } }
                knopf("Tab", symbol: "arrow.right.to.line") { Task { _ = await nova.browserEingabe("taste", taste: "Tab") } }
                knopf("Löschen", symbol: "delete.left") { Task { _ = await nova.browserEingabe("taste", taste: "Backspace") } }
            }
            HStack(spacing: 10) {
                knopf("Hoch", symbol: "arrow.up") { Task { _ = await nova.browserEingabe("scroll", y: 250) } }
                knopf("Runter", symbol: "arrow.down") { Task { _ = await nova.browserEingabe("scroll", y: 750) } }
                knopf("Beenden", symbol: "xmark") {
                    laeuft = false
                    bild = nil
                    Task { await nova.browserBeenden() }
                }
            }
        }
    }

    /// Offene Tabs: Tipp wechselt, Kreuz schließt. Unten eine Adresse für einen neuen Tab.
    private var tabBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Offene Tabs")
                .font(.footnote.weight(.medium))
                .foregroundStyle(farbe.tinte2)
            ForEach(tabs) { tab in
                HStack(spacing: 8) {
                    Button {
                        Task {
                            _ = await nova.browserEingabe("tab_vor", x: tab.nr)
                            if let liste = await nova.browserTabs() { tabs = liste }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.vorne ? "checkmark.circle.fill" : "circle")
                            Text(tab.titel.isEmpty ? (tab.host.isEmpty ? "Ohne Titel" : tab.host) : tab.titel)
                                .font(.footnote)
                                .lineLimit(1)
                            Spacer()
                            if !tab.host.isEmpty {
                                Text(tab.host).font(.footnote).lineLimit(1).foregroundStyle(farbe.tinte2)
                            }
                        }
                        .foregroundStyle(farbe.tinte)
                        .frame(minHeight: Mass.fingerziel)
                        .contentShape(Rectangle())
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
                                .foregroundStyle(farbe.tinte2)
                                .frame(width: Mass.fingerziel, height: Mass.fingerziel)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Tab schließen")
                    }
                }
            }
            HStack(spacing: 10) {
                TextField("Neuer Tab, z. B. GitHub", text: $neueAdresse, prompt: Text("Neuer Tab, z. B. GitHub"), axis: .horizontal)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.go)
                    .onSubmit { neuerTab() }
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                knopf("Neu", symbol: "plus") { neuerTab() }
            }
            HStack(spacing: 8) {
                schnell("GitHub")
                schnell("Apple")
                schnell("App Store Connect")
            }
            HStack(spacing: 8) {
                schnell("iCloud")
                schnell("Google")
                schnell("Amazon")
            }
        }
    }

    /// Anmeldung mit der Passwörter-App: Die Felder tragen die Inhaltsart „Benutzername“ und „Kennwort“, darum bietet das
    /// iPhone dort seine Passwörter an (Face ID). Erst in das Feld im Browser tippen, dann hier eintragen. Nichts wird gemerkt.
    private var anmeldeBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Anmelden mit Passwörter-App")
                .font(.footnote.weight(.medium))
                .foregroundStyle(farbe.tinte2)
            HStack(spacing: 10) {
                TextField("Benutzername", text: $benutzer, prompt: Text("Benutzername"), axis: .horizontal)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                knopf("Eintragen", symbol: "person") {
                    let t = String(benutzer.prefix(300))
                    benutzer = ""
                    if !t.isEmpty { Task { _ = await nova.browserEingabe("text", text: t) } }
                }
            }
            HStack(spacing: 10) {
                SecureField("Kennwort", text: $kennwort, prompt: Text("Kennwort"))
                    .textContentType(.password)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Mass.fingerziel)
                    .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
                knopf("Eintragen", symbol: "key") {
                    let t = String(kennwort.prefix(300))
                    kennwort = ""
                    if !t.isEmpty { Task { _ = await nova.browserEingabe("text", text: t) } }
                }
            }
        }
    }

    private func neuerTab() {
        let name = neueAdresse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        neueAdresse = ""
        neuerTab(String(name.prefix(300)))
    }

    private func schnell(_ name: String) -> some View {
        knopf(name, symbol: "globe") { neuerTab(name) }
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

    /// Ein Name wie „GitHub“ oder eine Adresse; der Dienst macht daraus die Seite. Der Browser prüft sie noch einmal.
    private func oeffneAdresse() {
        let name = adresse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        adresse = ""
        Task { _ = await nova.browserEingabe("gehe", text: String(name.prefix(300))) }
    }

    private func sendeText() {
        let text = String(eingabe.prefix(300))
        guard !text.isEmpty else { return }
        eingabe = ""
        Task { _ = await nova.browserEingabe("text", text: text) }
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
        .modifier(Glas(form: RoundedRectangle(cornerRadius: 14, style: .continuous)))
    }
}
