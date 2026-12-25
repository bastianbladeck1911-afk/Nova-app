// Nova zeigt Räume zuerst. Ein langer Druck öffnet ausschließlich die Einzelansicht.
import SwiftUI

struct HausAnsicht: View {
    @State private var offen: LichtRaum?

    var body: some View {
        HausSeite(ziel: nil) { offen = $0 }
            // Während der Rückkehr liegt die Übersicht bereits unter der Raumansicht.
            // Eine Berührung darf nur die tatsächlich offene Ebene erreichen.
            .allowsHitTesting(offen == nil)
            .accessibilityHidden(offen != nil)
            .navigationDestination(item: $offen) { raum in
                HausSeite(ziel: raum, oeffnen: nil)
            }
    }
}

private struct HausSeite: View {
    let ziel: LichtRaum?
    let oeffnen: ((LichtRaum) -> Void)?
    @Environment(\.dynamicTypeSize) private var schriftgroesse
    @State private var schaltet: LichtRaum?
    @State private var raumAufgabe: Task<Void, Never>?
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema
    @State private var beschaeftigt: String?
    @State private var einzelAufgabe: Task<Void, Never>?
    @State private var dimmen: Kachel?
    @State private var getippt = 0
    @State private var prueftFreigaben = false
    @AppStorage(AppAblauf.haus.schluessel) private var automatisch = true
    @Environment(\.scenePhase) private var phase

    private var farbe: Tiefblau { .fuer(schema) }
    private var aktuell: Bool { HausRegeln.aktuell(nova.hausZeit, jetzt: Date()) }
    private var schaltbar: Bool { nova.hausZugang && aktuell && nova.schaltzeit && nova.hausHinweis == nil }
    private let nacht = "Nachtruhe · Schalten ist von 8 bis 22 Uhr möglich."
    private let spalten = [GridItem(.adaptive(minimum: 148), spacing: 12)]

    init(ziel: LichtRaum?, oeffnen: ((LichtRaum) -> Void)?) {
        self.ziel = ziel
        self.oeffnen = oeffnen
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier schaltest du Licht und mehr, nach Räumen sortiert. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if nova.basis?.hausFest != true {
                    satz("Die sichere Liste für dein Zuhause ist noch nicht eingerichtet. Bis dahin fragt Nova hier keine Geräte ab und schaltet nichts.")
                } else if nova.basis?.eingeschraenkt == true {
                    satz("In dieser eingeschränkten Sitzung kannst du das Haus nicht steuern.")
                } else if let fehler = nova.hausAnmeldefehler {
                    satz(fehler)
                    Button("Zur Anmeldung") { nova.sperren() }
                        .buttonStyle(Nebenknopf())
                } else if let raeume = nova.raeume {
                    if let hinweis = nova.hausHinweis {
                        satz(hinweis)
                        if let bis = nova.hausPauseBis, bis > Date() {
                            TimelineView(.periodic(from: .now, by: 1)) { zeit in
                                if zeit.date < bis {
                                    Text(bis, style: .timer).monospacedDigit()
                                } else {
                                    Button("Erneut prüfen") { Task { await nova.hausLaden() } }
                                }
                            }
                        } else {
                            Button("Erneut prüfen") { Task { await nova.hausLaden() } }
                        }
                    } else {
                        mitHausuhr {
                            if aktuell {
                                VStack(alignment: .leading, spacing: 28) {
                                    raumwahl(raeume)
                                    geraete(raeume)
                                }
                            } else {
                                veraltet
                            }
                        }
                    }
                } else if let meldung = nova.meldung {
                    satz(meldung)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
                if nova.raeume != nil, let meldung = nova.meldung {
                    satz(meldung)
                }
            }
            .padding(.horizontal, Mass.rand)
            .padding(.vertical, Mass.abstand)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(TiefblauGrund())
        .navigationTitle(ziel?.rawValue ?? "Haussteuerung")
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: [phase == .active, nova.hausZugang, automatisch]) {
            guard phase == .active, nova.hausZugang else { return }
            await nova.hausBeobachten(automatisch: automatisch)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: getippt)
        .refreshable {
            await nova.hausLaden()
        }
        .onDisappear {
            raumAufgabe?.cancel()
            einzelAufgabe?.cancel()
        }
        .onChange(of: phase) { _, neu in
            guard neu != .active else { return }
            raumAufgabe?.cancel()
            einzelAufgabe?.cancel()
        }
        .onChange(of: nova.hausZugang) { _, offen in
            if !offen { dimmen = nil }
        }
        .sheet(item: $dimmen) { kachel in
            mitHausuhr { dimmer(kachel) }
        }
    }

    // Die Nachtruhe beginnt zur vollen Stunde. Zusätzlich einmal genau nach Ablauf
    // der 90 Sekunden prüfen. Auch ein bereits geöffneter Regler folgt denselben Grenzen.
    private func mitHausuhr<Inhalt: View>(@ViewBuilder _ inhalt: @escaping () -> Inhalt) -> some View {
        TimelineView(.everyMinute) { _ in
            let jetzt = Date()
            let ablauf = (nova.hausZeit ?? .distantPast).addingTimeInterval(90.1)
            TimelineView(.explicit(ablauf > jetzt ? [jetzt, ablauf] : [jetzt])) { _ in
                inhalt()
            }
        }
    }

    private var veraltet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Die Hausdaten sind veraltet.", systemImage: "clock")
            Button("Jetzt aktualisieren") { Task { await nova.hausLaden() } }
                .buttonStyle(Nebenknopf())
                .disabled(nova.schaltetGerade != 0)
        }
    }

    @ViewBuilder
    private func geraete(_ raeume: [Raum]) -> some View {
        if ziel == nil && raeume.isEmpty && nova.messungen.isEmpty && nova.hausHinweis == nil && nova.meldung == nil {
            VStack(alignment: .leading, spacing: 12) {
                Label("Noch keine Geräte sichtbar", systemImage: "house")
                    .font(KP.dm(17,fett: true))
                satz("Lampen, Szenen, Temperatur und Wetter erscheinen hier, sobald sie auf dem Nova-Server einzeln freigegeben sind.")
                Button {
                    guard !prueftFreigaben else { return }
                    prueftFreigaben = true
                    Task {
                        defer { prueftFreigaben = false }
                        await nova.hausLaden()
                    }
                } label: {
                    Label(prueftFreigaben ? "Prüfe Freigaben …" : "Erneut prüfen", systemImage: "arrow.clockwise")
                }
                .buttonStyle(Nebenknopf())
                .disabled(prueftFreigaben)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18).glas()
        }
        if let ziel {
            if let raum = ziel.finden(in: raeume) {
                block(raum)
            }
        } else {
            ForEach(Array(nova.messungen.enumerated()), id: \.offset) { _, messung in
                HStack {
                    Image(systemName: messung.art == "wetter" ? "cloud.sun" : "thermometer.medium")
                    VStack(alignment: .leading) {
                        Text(verbatim: messung.name).font(KP.dm(17,fett: true))
                        Text(verbatim: messung.raum).font(KP.dm(13))
                    }
                    Spacer()
                    Text(verbatim: messung.wert).font(KP.dm(17,fett: true))
                }.padding().glas()
            }
            ForEach(raeume.filter { LichtRaum(name: $0.name) == nil }) { raum in
                block(raum)
            }
        }
    }

    @ViewBuilder
    private func dimmer(_ kachel: Kachel) -> some View {
        if nova.hausHinweis == nil && !aktuell {
            VStack(spacing: 20) {
                veraltet
                Button("Schließen") { dimmen = nil }
            }.padding()
        } else if !nova.schaltzeit {
            VStack(spacing: 20) {
                Label(nacht, systemImage: "moon")
                Button("Schließen") { dimmen = nil }
            }.padding()
        } else if let aktuell = nova.hausKachel(kachel.kennung), aktuell.name == kachel.name,
           aktuell.art == .licht, aktuell.erreichbar, nova.hausHinweis == nil {
            HelligkeitBlatt(kachel: aktuell, wartet: beschaeftigt != nil || nova.schaltetGerade != 0) { prozent in
                if let wunsch = HausRegeln.helligkeit(aktuell, prozent: prozent) {
                    schalte(aktuell, wunsch)
                }
            }
        } else {
            VStack(spacing: 20) {
                Text(nova.hausHinweis ?? "Die Lampe ist gerade nicht erreichbar.")
                Button("Schließen") { dimmen = nil }
            }
            .padding()
        }
    }

    @ViewBuilder
    private func raumwahl(_ raeume: [Raum]) -> some View {
        let bereit = aktuell && nova.hausHinweis == nil
        VStack(alignment: .leading, spacing: 14) {
            if !nova.schaltzeit && !raeume.isEmpty {
                Label(nacht, systemImage: "moon")
                    .font(KP.dm(15))
            }
            if let ziel {
                if let raum = ziel.finden(in: raeume) {
                    let lampen = HausRegeln.geraete(raum)
                    if !lampen.isEmpty {
                        let reihe = schriftgroesse.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
                        reihe {
                            alleKnopf(ziel, in: raeume, an: true, bereit: bereit)
                            alleKnopf(ziel, in: raeume, an: false, bereit: bereit)
                        }
                        if schaltet == ziel {
                            HStack {
                                ProgressView()
                                Text(HausRegeln.raumstand(raum))
                            }
                        }
                        if nova.schaltzeit && lampen.contains(where: { !$0.erreichbar }) {
                            satz("Einzelne Lampen sind nicht erreichbar. Die übrigen kannst du einzeln schalten.")
                        }
                    }
                } else if nova.hausHinweis == nil {
                    satz("Für diesen Raum sind gerade keine Geräte verfügbar.")
                }
            } else if !raeume.isEmpty {
                let spalte = GridItem(.flexible(minimum: 0), spacing: 12)
                LazyVGrid(columns: schriftgroesse >= .xxLarge ? [spalte] : [spalte, spalte], spacing: 12) {
                    ForEach(LichtRaum.allCases) { raum in
                        raumTaste(raum, in: raeume, bereit: bereit)
                    }
                }
                Text(nova.schaltzeit ? "Tippen schaltet das Licht. Gedrückt halten öffnet den Raum." : "Tippen öffnet den Raum.")
                    .font(KP.dm(15))
                    .foregroundStyle(farbe.tinte2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if nova.hausZeit != nil {
                HStack {
                    TimelineView(.periodic(from: .now, by: 2)) { _ in
                        if let zeit = nova.hausZeit {
                            Text("Gelesen um " + zeit.formatted(date: .omitted, time: .standard))
                                .font(KP.dm(13))
                                .foregroundStyle(farbe.tinte2)
                        }
                    }
                    Spacer()
                    Button { Task { await nova.hausLaden() } } label: {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: Mass.fingerziel, height: Mass.fingerziel)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(nova.schaltetGerade != 0)
                    .accessibilityLabel("Lichtzustand aktualisieren")
                }
            }
        }
    }

    private func raumTaste(_ ziel: LichtRaum, in raeume: [Raum], bereit: Bool) -> some View {
        let raum = ziel.finden(in: raeume)
        let plan = bereit && nova.schaltzeit ? RaumSchaltung(ziel, in: raeume) : nil
        let schaltbar = plan != nil && schaltet == nil && nova.schaltetGerade == 0
        let an = bereit && (raum.map(HausRegeln.anzahlAn) ?? 0) > 0
        let farbton = an ? farbe.aufAktion : farbe.tinte
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        let stand = bereit ? (raum.map(HausRegeln.raumstand) ?? "Keine Lampen") : "Stand unklar"
        let status = schaltet == ziel ? "Schalte … · " + stand : stand
        let aktion = plan?.einschalten == true ? "Alle Lampen einschalten" : "Alle Lampen ausschalten"
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: ziel.symbol)
                    .font(KP.titel(23).weight(.medium))
                Spacer()
                if schaltet == ziel {
                    ProgressView().tint(farbton)
                } else if plan != nil {
                    Image(systemName: "power")
                        .font(KP.dm(17,fett: true))
                        .frame(width: 32, height: 32)
                        .background(farbton.opacity(an ? 0.15 : 0.08), in: Circle())
                } else if bereit && raum != nil {
                    Image(systemName: "chevron.right")
                } else {
                    Image(systemName: "exclamationmark.circle")
                }
            }
            .frame(minHeight: 32)
            .padding(.bottom, 10)
            Text(verbatim: ziel.rawValue)
                .font(KP.dm(17,fett: true))
                .minimumScaleFactor(0.85)
                .lineLimit(schriftgroesse.isAccessibilitySize ? 2 : 1)
            Text(status)
                .font(KP.dm(15))
                .foregroundStyle(an ? farbe.aufAktion.opacity(0.85) : farbe.tinte2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(farbton)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(form.fill(farbe.aktion).opacity(an ? 1 : 0))
        .modifier(Glas(form: form, bedienbar: true))
        .contentShape(form)
        .gesture(
            LongPressGesture(minimumDuration: 0.5, maximumDistance: 12)
                .exclusively(before: TapGesture())
                .onEnded { ereignis in
                    switch ereignis {
                    case .first(true): oeffnen?(ziel)
                    case .first(false): break
                    case .second:
                        if schaltbar, let plan { raumTippen(plan) }
                        else if !bereit { Task { await nova.hausLaden() } }
                        else if plan == nil { oeffnen?(ziel) }
                    }
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("raum-" + ziel.rawValue)
        .accessibilityLabel(Text(ziel.rawValue))
        .accessibilityValue(Text(status))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text(schaltbar ? aktion + ". Weitere Aktion öffnet den Raum." : "Raum öffnen"))
        .accessibilityAction {
            if schaltbar, let plan { raumTippen(plan) } else { oeffnen?(ziel) }
        }
        .accessibilityAction(named: Text("Raum öffnen")) { oeffnen?(ziel) }
    }

    private func alleKnopf(_ ziel: LichtRaum, in raeume: [Raum], an: Bool, bereit: Bool) -> some View {
        let plan = RaumSchaltung(ziel, in: raeume, einschalten: an)
        return Button {
            if let plan { raumTippen(plan) }
        } label: {
            Label(an ? "Alle an" : "Alle aus", systemImage: an ? "lightbulb.fill" : "lightbulb.slash")
                .font(KP.dm(15,fett: true))
                .frame(maxWidth: .infinity, minHeight: Mass.knopf)
                .glas(ecke: Mass.eckeKlein, bedienbar: true)
        }
        .buttonStyle(.plain)
        .disabled(!bereit || !nova.schaltzeit || plan == nil || schaltet != nil || nova.schaltetGerade != 0)
        .accessibilityIdentifier(an ? "raum-alle-an" : "raum-alle-aus")
    }

    private func raumTippen(_ plan: RaumSchaltung) {
        guard schaltbar, schaltet == nil, beschaeftigt == nil, nova.schaltetGerade == 0, phase == .active else { return }
        schaltet = plan.raum
        getippt += 1
        raumAufgabe = Task {
            defer {
                schaltet = nil
                raumAufgabe = nil
            }
            guard phase == .active, !Task.isCancelled else { return }
            await nova.raumSchalten(plan)
        }
    }

    private func satz(_ text: String) -> some View {
        Text(text)
            .font(KP.dm(17))
            .foregroundStyle(farbe.tinte2)
    }

    private func block(_ raum: Raum) -> some View {
        let szenen = HausRegeln.szenen(raum)
        let geraete = HausRegeln.geraete(raum)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: ziel == nil ? raum.name : (geraete.isEmpty ? "Szenen" : "Lampen"))
                    .font(KP.titel(23))
                    .foregroundStyle(farbe.tinte)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if HausRegeln.anzahlAn(raum) > 0 {
                    Text("\(HausRegeln.anzahlAn(raum)) an")
                        .font(KP.dm(15))
                        .monospacedDigit()
                        .foregroundStyle(farbe.tinte2)
                }
            }
            if !szenen.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(szenen) { szene in
                            szenenKnopf(szene)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()                            // die Reihe läuft bis zum Bildschirmrand
            }
            LazyVGrid(columns: spalten, alignment: .leading, spacing: 12) {
                ForEach(geraete) { kachel in
                    kachelKnopf(kachel)
                }
            }
        }
    }

    /// Eine Szene: ein Glasknopf in Pillenform. Ein Tipp startet sie.
    private func szenenKnopf(_ szene: Kachel) -> some View {
        Button {
            tippe(szene)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: HausRegeln.symbol(szene))
                    .font(.system(size: 15, weight: .medium))
                    .accessibilityHidden(true)
                Text(verbatim: szene.name)
                    .font(KP.dm(15).weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(farbe.tinte)
            .padding(.horizontal, 16)
            .frame(minHeight: Mass.fingerziel)
            .glas(ecke: Mass.fingerziel / 2, bedienbar: true)
        }
        .buttonStyle(.plain)
        .disabled(!schaltbar || !szene.erreichbar || beschaeftigt != nil || nova.schaltetGerade != 0)
        .opacity(nova.schaltzeit ? 1 : 0.7)
        .overlay { if beschaeftigt == szene.kennung { ProgressView() } }
        .accessibilityLabel("Szene \(szene.name)")
        .accessibilityHint(Text(nova.schaltzeit ? "Startet die Szene" : nacht))
    }

    /// Eine freigegebene Lampe. An: helle Fläche, dunkle Schrift. Aus: Glas.
    private func kachelKnopf(_ kachel: Kachel) -> some View {
        let wartet = beschaeftigt == kachel.kennung
        let status = wartet ? "Schalte …" : HausRegeln.zustand(kachel)
        let an = kachel.an && kachel.erreichbar
        let schrift = an ? farbe.aufAktion : farbe.tinte
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        return Button {
            tippe(kachel)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: HausRegeln.symbol(kachel))
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(schrift)
                    .frame(height: 28, alignment: .topLeading)
                    .accessibilityHidden(true)
                Spacer(minLength: 14)
                Text(verbatim: kachel.name)
                    .font(KP.dm(15,fett: true))
                    .foregroundStyle(schrift)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(status)
                    .font(KP.dm(13))
                    .monospacedDigit()
                    .foregroundStyle(an ? farbe.aufAktion.opacity(0.7) : farbe.tinte2)
                    .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background(form.fill(farbe.aktion).opacity(an ? 1 : 0))
            .modifier(Glas(form: form, bedienbar: true))
            .contentShape(form)
        }
        .buttonStyle(.plain)
        .disabled(!kachel.erreichbar || !schaltbar || beschaeftigt != nil || nova.schaltetGerade != 0)
        .opacity(!kachel.erreichbar ? 0.45 : (nova.schaltzeit ? 1 : 0.7))
        .accessibilityLabel(Text(kachel.name + ", " + status))
        .accessibilityHint(Text(nova.schaltzeit ? (kachel.an ? "Schaltet aus" : "Schaltet an") : nacht))
        .overlay(alignment: .topTrailing) {
            if wartet {
                ProgressView().tint(schrift).frame(width: Mass.fingerziel, height: Mass.fingerziel)
            } else if !nova.schaltzeit {
                Image(systemName: "moon").foregroundStyle(schrift)
                    .frame(width: Mass.fingerziel, height: Mass.fingerziel)
                    .accessibilityHidden(true)
            } else if kachel.art == .licht, kachel.erreichbar, schaltbar {
                Button {
                    guard nova.schaltetGerade == 0 else { return }
                    dimmen = kachel
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(an ? farbe.aufAktion.opacity(0.7) : farbe.tinte2)
                        .frame(width: Mass.fingerziel, height: Mass.fingerziel)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Helligkeit von \(kachel.name)")
            }
        }
    }

    private func tippe(_ kachel: Kachel) {
        if let wunsch = HausRegeln.tipp(kachel) {
            schalte(kachel, wunsch)
        }
    }

    private func schalte(_ kachel: Kachel, _ wunsch: Schaltwunsch) {
        guard phase == .active, schaltbar, schaltet == nil, nova.schaltetGerade == 0, beschaeftigt == nil else { return }
        getippt += 1
        beschaeftigt = kachel.kennung
        einzelAufgabe = Task {
            defer { beschaeftigt = nil; einzelAufgabe = nil }
            guard phase == .active, !Task.isCancelled else { return }
            await nova.schalten(kachel, wunsch)
            if kachel.art == .szene && nova.hausHinweis == nil && nova.hausZugang && !Task.isCancelled {
                await nova.hausLaden()
                if !automatisch {
                    do { try await Task.sleep(nanoseconds: 1_200_000_000) } catch { return }
                    await nova.hausLaden(leise: true)
                }
            }
        }
    }
}

/// Das Blatt für die Helligkeit einer Lampe: eine große Zahl, ein Regler. Gesendet wird, wenn der Finger loslässt.
struct HelligkeitBlatt: View {
    let kachel: Kachel
    let wartet: Bool
    let setzen: (Int) -> Void

    @Environment(\.colorScheme) private var schema
    @Environment(\.dismiss) private var schliessen
    @State private var wert: Double = 50
    @State private var bewegt = false

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: kachel.name)
                    .font(KP.titel(21))
                    .foregroundStyle(farbe.tinte)
                    .lineLimit(1)
                Spacer()
                Button("Fertig") {
                    schliessen()
                }
                .font(KP.dm(17,fett: true))
                .foregroundStyle(farbe.tinte)
                .frame(minWidth: Mass.fingerziel, minHeight: Mass.fingerziel)
            }
            Text("\(Int(wert)) %")
                .font(KP.titel(34))
                .monospacedDigit()
                .foregroundStyle(farbe.tinte)
                .accessibilityHidden(true)
            Slider(value: $wert, in: 1...100, step: 1) { bewegtSich in
                bewegt = bewegtSich
                if !bewegtSich {
                    setzen(Int(wert))
                }
            }
            .disabled(wartet)
            .tint(farbe.tinte)
            .accessibilityLabel("Helligkeit")
            .accessibilityValue("\(Int(wert)) Prozent")
            if wartet { ProgressView("Helligkeit einstellen …") }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(TiefblauGrund())
        .presentationDetents([.height(260)])
        .onChange(of: kachel, initial: true) { _, neu in
            if !bewegt { wert = Double(neu.helligkeit ?? 50) }
        }
        .onChange(of: wartet) { _, neu in
            if !neu && !bewegt { wert = Double(kachel.helligkeit ?? 50) }
        }
    }
}
