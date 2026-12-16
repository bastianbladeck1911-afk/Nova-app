import SwiftUI

enum AppAblauf: String, CaseIterable, Identifiable {
    case morgen = "Morgenübersicht"
    case abgleich = "Termine automatisch abgleichen"
    case haus = "Licht und Wetter aktualisieren"
    var id: String { rawValue }
    var schluessel: String {
        switch self {
        case .morgen: return "Nova.Ablauf.Morgen"
        case .abgleich: return "Nova.Ablauf.Abgleich"
        case .haus: return "Nova.Ablauf.Haus"
        }
    }

    var an: Bool { UserDefaults.standard.object(forKey: schluessel) as? Bool ?? true }
}

private struct AppAblaufZeile: View {
    let eintrag: AppAblauf
    @AppStorage private var aktiv: Bool
    init(_ eintrag: AppAblauf) {
        self.eintrag = eintrag
        _aktiv = AppStorage(wrappedValue: true, eintrag.schluessel)
    }
    var body: some View {
        VStack(alignment: .leading) {
            Toggle(eintrag.rawValue, isOn: $aktiv)
            if aktiv {
                Button("Entfernen") { aktiv = false }.font(.footnote).frame(minHeight: 40)
            } else {
                Button("Wieder hinzufügen") { aktiv = true }.font(.footnote).frame(minHeight: 40)
            }
        }
        .padding(14).glas()
    }
}

struct AblaufAuswahl: View {
    @State private var auswahl = false
    @State private var stand = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Auf diesem iPhone").font(.headline)
                Spacer()
                Button { auswahl = true } label: { Label("Hinzufügen", systemImage: "plus") }
            }
            ForEach(AppAblauf.allCases) { ablauf in AppAblaufZeile(ablauf) }.id(stand)
            Text("Diese Aufgaben laufen bei offener App mit deinen Freigaben. Entfernen schaltet sie nur aus. Du kannst sie jederzeit wieder hinzufügen.").font(.footnote)
        }
        .confirmationDialog("Aufgabe hinzufügen", isPresented: $auswahl) {
            ForEach(AppAblauf.allCases.filter { !$0.an }) { a in
                Button(a.rawValue) { UserDefaults.standard.set(true, forKey: a.schluessel); stand += 1 }
            }
            Button("Schließen", role: .cancel) {}
        } message: {
            Text(AppAblauf.allCases.allSatisfy(\.an) ? "Alle verfügbaren Aufgaben sind bereits eingeschaltet." : "Was soll Nova wieder übernehmen?")
        }
    }
}

struct ServerAblauf: View {
    let eintrag: StandGesamt.Hintergrund.Eintrag
    @EnvironmentObject private var nova: Nova
    @State private var plan: BasisPlan?
    private static let erlaubt: Set<String> = ["codex", "vertretung", "gesundheit", "takt", "wuensche", "weiter"]

    var body: some View {
        if Self.erlaubt.contains(eintrag.kennung), let basis = nova.basis, let wahl = basis.zeitwahl {
            VStack(alignment: .leading, spacing: 10) {
                if let aktiv = wahl[eintrag.kennung] {
                    Text(aktiv ? "Gewählt · An" : "Gewählt · Aus").font(.footnote)
                }
                HStack {
                    Button(wahl[eintrag.kennung] == false ? "Hinzufügen" : "An") {
                        plan = BasisPlan(basis, "„\(eintrag.name)“ auf dem Nova-Server einschalten?", "ablauf_an", eintrag.kennung)
                    }
                    Spacer()
                    Button("Aus / Entfernen") {
                        plan = BasisPlan(basis, "„\(eintrag.name)“ auf dem Nova-Server anhalten? Es wird nichts gelöscht.", "ablauf_aus", eintrag.kennung)
                    }
                }.frame(minHeight: 44)
                if let plan {
                    Text(plan.frage)
                    HStack {
                        Button("Abbrechen") { self.plan = nil }
                        Spacer()
                        Button("Mit Face ID bestätigen") {
                            self.plan = nil
                            Task { _ = await nova.basisLaden(plan) }
                        }
                    }.frame(minHeight: 44)
                }
            }.disabled(nova.basisLaedt)
        }
    }
}