// Nova zeigt Räume zuerst. Ein langer Druck öffnet ausschließlich die Einzelansicht.
import SwiftUI

struct HausAnsicht: View {
    @State private var offen: LichtRaum?

    var body: some View {
        HausSeite(ziel: nil) { offen = $0 }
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
    @State private var beschaeftigt: Set<String> = []
    @State private var dimmen: Kachel?
    @State private var getippt = 0
    @State private var prueftFreigaben = false
    @AppStorage(AppAblauf.haus.schluessel) private var automatisch = true
    @Environment(\.scenePhase) private var phase

    private var farbe: Tiefblau { .fuer(schema) }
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
                } else if let raeume = nova.raeume {
                    raumwahl(raeume)
                    if let hinweis = nova.hausHinweis {
                        satz(hinweis)
                        Button("Erneut prüfen") { Task { await nova.hausLaden() } }
                    }
                    if ziel == nil && raeume.isEmpty && nova.messungen.isEmpty && nova.hausHinweis == nil && nova.meldung == nil {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Noch keine Geräte sichtbar", systemImage: "house")
                                .font(.headline)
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
                                    Text(verbatim: messung.name).font(.headline)
                                    Text(verbatim: messung.raum).font(.footnote)
                                }
                                Spacer()
                                Text(verbatim: messung.wert).font(.headline)
                            }.padding().glas()
                        }
                        ForEach(raeume.filter { LichtRaum(name: $0.name) == nil }) { raum in
                            block(raum)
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
        .task(id: phase) {
            guard phase == .active, nova.basis?.hausFest == true else { return }
            await nova.hausLaden()
            while automatisch && !Task.isCancelled {                             // nur solange diese Seite offen ist
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                if Task.isCancelled { break }
                await nova.hausLaden(leise: true)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: getippt)
        .refreshable {
            await nova.hausLaden()
        }
        .onDisappear { raumAufgabe?.cancel() }
        .sheet(item: $dimmen) { kachel in
            HelligkeitBlatt(kachel: kachel) { prozent in
                if let wunsch = HausRegeln.helligkeit(kachel, prozent: prozent) {
                    schalte(kachel, wunsch)
                }
            }
        }
    }

    @ViewBuilder
    private func raumwahl(_ raeume: [Raum]) -> some View {
        TimelineView(.periodic(from: nova.hausZeit ?? .now, by: 5)) { _ in
            let frisch = HausRegeln.aktuell(nova.hausZeit, jetzt: Date())
            let bereit = frisch && nova.hausHinweis == nil
            let zeit = nova.hausZeit
            VStack(alignment: .leading, spacing: 14) {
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
                            if lampen.contains(where: { !$0.erreichbar }) {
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
                    Text("Tippen schaltet das Licht. Gedrückt halten öffnet den Raum.")
                        .font(.subheadline)
                        .foregroundStyle(farbe.tinte2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let zeit {
                    HStack {
                        Text((frisch ? "Gelesen um " : "Veraltet. Zuletzt gelesen um ") +
                             zeit.formatted(date: .omitted, time: .standard))
                            .font(.footnote)
                            .foregroundStyle(farbe.tinte2)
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
    }

    private func raumTaste(_ ziel: LichtRaum, in raeume: [Raum], bereit: Bool) -> some View {
        let raum = ziel.finden(in: raeume)
        let plan = bereit ? RaumSchaltung(ziel, in: raeume) : nil
        let schaltbar = plan != nil && schaltet == nil && nova.schaltetGerade == 0
        let an = bereit && (raum.map(HausRegeln.anzahlAn) ?? 0) > 0
        let farbton = an ? farbe.aufAktion : farbe.tinte
        let form = RoundedRectangle(cornerRadius: Mass.eckeGlas, style: .continuous)
        let stand = bereit ? (raum.map(HausRegeln.raumstand) ?? "Keine Lampen") : "Stand unklar"
        let status = schaltet == ziel ? "Schalte …" : stand
        let aktion = plan?.einschalten == true ? "Alle Lampen einschalten" : "Alle Lampen ausschalten"
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: ziel.symbol)
                    .font(.title2.weight(.medium))
                Spacer()
                if schaltet == ziel {
                    ProgressView().tint(farbton)
                } else if plan != nil {
                    Image(systemName: "power")
                        .font(.body.weight(.semibold))
                        .frame(width: 32, height: 32)
                        .background(farbton.opacity(an ? 0.15 : 0.08), in: Circle())
                } else {
                    Image(systemName: "exclamationmark.circle")
                }
            }
            .frame(minHeight: 32)
            .padding(.bottom, 10)
            Text(verbatim: ziel.rawValue)
                .font(.headline)
                .minimumScaleFactor(0.85)
                .lineLimit(schriftgroesse.isAccessibilitySize ? 2 : 1)
            Text(status)
                .font(.subheadline)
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
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Mass.knopf)
                .glas(ecke: Mass.eckeKlein, bedienbar: true)
        }
        .buttonStyle(.plain)
        .disabled(!bereit || plan == nil || schaltet != nil || nova.schaltetGerade != 0)
        .accessibilityIdentifier(an ? "raum-alle-an" : "raum-alle-aus")
    }

    private func raumTippen(_ plan: RaumSchaltung) {
        guard schaltet == nil, nova.schaltetGerade == 0, phase == .active else { return }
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
            .font(.body)
            .foregroundStyle(farbe.tinte2)
    }

    private func block(_ raum: Raum) -> some View {
        let szenen = HausRegeln.szenen(raum)
        let geraete = HausRegeln.geraete(raum)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: ziel == nil ? raum.name : (geraete.isEmpty ? "Szenen" : "Lampen"))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(farbe.tinte)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if HausRegeln.anzahlAn(raum) > 0 {
                    Text("\(HausRegeln.anzahlAn(raum)) an")
                        .font(.subheadline)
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
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(farbe.tinte)
            .padding(.horizontal, 16)
            .frame(minHeight: Mass.fingerziel)
            .glas(ecke: Mass.fingerziel / 2, bedienbar: true)
        }
        .buttonStyle(.plain)
        .disabled(beschaeftigt.contains(szene.kennung) || nova.schaltetGerade != 0)
        .opacity(beschaeftigt.contains(szene.kennung) ? 0.5 : 1)
        .accessibilityLabel("Szene \(szene.name)")
        .accessibilityHint("Startet die Szene")
    }

    /// Eine freigegebene Lampe. An: helle Fläche, dunkle Schrift. Aus: Glas.
    private func kachelKnopf(_ kachel: Kachel) -> some View {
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
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(schrift)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(HausRegeln.zustand(kachel))
                    .font(.footnote)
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
        .disabled(!kachel.erreichbar || nova.schaltetGerade != 0)
        .opacity(!kachel.erreichbar ? 0.45 : 1)
        .animation(.novaHerein, value: an)
        .accessibilityLabel(HausRegeln.vorlesen(kachel))
        .accessibilityHint(kachel.an ? "Schaltet aus" : "Schaltet an")
        .overlay(alignment: .topTrailing) {
            if kachel.art == .licht, kachel.erreichbar {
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
        guard schaltet == nil, nova.schaltetGerade == 0, !beschaeftigt.contains(kachel.kennung) else { return }
        getippt += 1
        beschaeftigt.insert(kachel.kennung)
        Task {
            await nova.schalten(kachel, wunsch)
            if kachel.art == .szene && nova.hausHinweis == nil {
                await nova.hausLaden()                           // eine Szene ändert mehrere Lampen
                try? await Task.sleep(nanoseconds: 1_200_000_000)  // Lampen brauchen einen Moment
                await nova.hausLaden(leise: true)
            }
            beschaeftigt.subtract([kachel.kennung])
        }
    }
}

/// Das Blatt für die Helligkeit einer Lampe: eine große Zahl, ein Regler. Gesendet wird, wenn der Finger loslässt.
struct HelligkeitBlatt: View {
    let kachel: Kachel
    let setzen: (Int) -> Void

    @Environment(\.colorScheme) private var schema
    @Environment(\.dismiss) private var schliessen
    @State private var wert: Double = 50

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: kachel.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(farbe.tinte)
                    .lineLimit(1)
                Spacer()
                Button("Fertig") {
                    schliessen()
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(farbe.tinte)
                .frame(minWidth: Mass.fingerziel, minHeight: Mass.fingerziel)
            }
            Text("\(Int(wert)) %")
                .font(.largeTitle.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(farbe.tinte)
                .accessibilityHidden(true)
            Slider(value: $wert, in: 1...100, step: 1) { bewegtSich in
                if !bewegtSich {
                    setzen(Int(wert))
                }
            }
            .tint(farbe.tinte)
            .accessibilityLabel("Helligkeit")
            .accessibilityValue("\(Int(wert)) Prozent")
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(TiefblauGrund())
        .presentationDetents([.height(260)])
        .onAppear {
            wert = Double(kachel.helligkeit ?? 50)
        }
    }
}
