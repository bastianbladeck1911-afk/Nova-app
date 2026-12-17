// Haussteuerung (Auftrag 025): Räume mit Kacheln, wie man es von der Home-App kennt.
// Eine Kachel, die an ist, wird hell und trägt dunkle Schrift; eine, die aus ist, bleibt ruhiges Glas. So sieht man
// auf einen Blick, wo Licht brennt, ohne eine zusätzliche Farbe. Szenen stehen als Reihe über den Geräten.
// Ein Tipp schaltet um. Lampen haben oben rechts einen kleinen Knopf für die Helligkeit.
// Die App zeigt nur, was der Dienst ihr gibt. Die Steckdose des Mini-PCs, Kameras und der Türöffner kommen von dort
// nie; die App kennt sie gar nicht. Gezeigt wird immer der Stand, den der Dienst nach dem Schalten zurückmeldet.
import SwiftUI

struct HausAnsicht: View {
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !nova.gekoppelt {
                    VerbindenHinweis(satz: "Hier schaltest du Licht und mehr, nach Räumen sortiert. Dafür muss die App einmal mit Nova zu Hause verbunden werden.")
                } else if nova.basis?.hausFest != true {
                    satz("Die sichere Liste für dein Zuhause ist noch nicht eingerichtet. Bis dahin fragt Nova hier keine Geräte ab und schaltet nichts.")
                } else if let raeume = nova.raeume {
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
                    if let hinweis = nova.hausHinweis {
                        satz(hinweis)
                    }
                    if raeume.isEmpty && nova.messungen.isEmpty && nova.hausHinweis == nil && nova.meldung == nil {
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
                    ForEach(raeume) { raum in
                        block(raum)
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
        .navigationTitle("Haussteuerung")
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
        .sheet(item: $dimmen) { kachel in
            HelligkeitBlatt(kachel: kachel) { prozent in
                if let wunsch = HausRegeln.helligkeit(kachel, prozent: prozent) {
                    schalte(kachel, wunsch)
                }
            }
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
                Text(verbatim: raum.name)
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
        .disabled(beschaeftigt.contains(szene.kennung))
        .opacity(beschaeftigt.contains(szene.kennung) ? 0.5 : 1)
        .accessibilityLabel("Szene \(szene.name)")
        .accessibilityHint("Startet die Szene")
    }

    /// Eine Lampe oder Steckdose. An: helle Fläche, dunkle Schrift. Aus: Glas.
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
        .disabled(!kachel.erreichbar)
        .opacity(!kachel.erreichbar ? 0.45 : 1)
        .animation(.novaHerein, value: an)
        .accessibilityLabel(HausRegeln.vorlesen(kachel))
        .accessibilityHint(kachel.an ? "Schaltet aus" : "Schaltet an")
        .overlay(alignment: .topTrailing) {
            if kachel.art == .licht, kachel.erreichbar {
                Button {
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
        guard !beschaeftigt.contains(kachel.kennung) else { return }
        getippt += 1
        beschaeftigt.insert(kachel.kennung)
        Task {
            await nova.schalten(kachel, wunsch)
            if kachel.art == .szene {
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
