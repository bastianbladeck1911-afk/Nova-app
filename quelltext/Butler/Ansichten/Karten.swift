// Karten mit Ja und Nein (Auftrag 025): Fragen von Zero und Novas Vorschlag im Gespräch.
// Eine Karte ist eine Glasfläche mit dem Text, wenn nötig einer Empfehlung, und zwei Knöpfen. Der Text ist nur Text:
// Die App führt nichts daraus aus und macht nichts darin anklickbar. Ein Ja gilt nur für genau diesen Text; das
// prüft der Dienst. Ob eine Frage Face ID braucht, sagt die Karte vorher.
import SwiftUI

/// Die gemeinsame Form: Text, Zusatz, Ja und Nein. Solange die Antwort unterwegs ist, sind die Knöpfe gesperrt.
struct JaNeinKarte: View {
    let symbol: String
    let text: String
    let zusatz: String?
    let ja: String?
    let nein: String
    let weglegen: () -> Void
    let antworten: (Bool) async -> Void
    @GestureState private var versatz: CGFloat = 0

    @Environment(\.colorScheme) private var schema
    @State private var unterwegs = false

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(farbe.tinte2)
                    .frame(width: 22)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: text)
                        .accessibilityIdentifier("kartenfrage")
                        .font(KP.dm(17))
                        .foregroundStyle(farbe.tinte)
                    if let zusatz, !zusatz.isEmpty {
                        Text(verbatim: zusatz)
                            .font(KP.dm(15))
                            .foregroundStyle(farbe.tinte2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: weglegen) {
                    Image(systemName: "tray.and.arrow.down")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Karte weglegen")
                .accessibilityHint("Ausblenden ohne zu antworten")
                .disabled(unterwegs)
            }
            HStack(spacing: 12) {
                if let ja {
                    Button(ja) { antworte(true) }
                        .buttonStyle(Hauptknopf(breit: true))
                }
                Button(nein) { antworte(false) }
                    .accessibilityIdentifier("kartennein")
                    .buttonStyle(Nebenknopf())
            }
            .disabled(unterwegs)
            .opacity(unterwegs ? 0.5 : 1)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glas()
        .contentShape(Rectangle())
        .offset(x: versatz)
        .simultaneousGesture(DragGesture(minimumDistance: 24).updating($versatz) { zug, wert, _ in
            let d = zug.translation
            if !unterwegs && -d.width > 1.6 * abs(d.height) { wert = max(-94, d.width * 0.6) }
        }.onEnded { zug in
            let d = zug.translation
            if !unterwegs && d.width < -78 && -d.width > 1.6 * abs(d.height) { weglegen() }
        })
    }

    private func antworte(_ wahl: Bool) {
        guard !unterwegs else { return }
        unterwegs = true
        Task {
            await antworten(wahl)
            unterwegs = false
        }
    }
}

/// Eine Frage von Zero (oder Novas eigene Frage zu den Lampen).
struct FrageKarte: View {
    let frage: Frage
    @EnvironmentObject private var nova: Nova

    var body: some View {
        JaNeinKarte(symbol: frage.stufe == .faceId ? "faceid" : "questionmark.circle",
                    text: frage.text,
                    zusatz: frage.empfehlung.isEmpty ? nil : "Empfehlung: \(frage.empfehlung)",
                    ja: frage.stufe == .faceId ? "Ja, mit Face ID" : "Ja",
                    nein: "Nein", weglegen: { nova.weglegen(frage) }) { wahl in
            await nova.beantworten(frage, ja: wahl)
        }
    }
}

/// Novas Vorschlag im Gespräch. Den Satz hat das feste Programm auf dem Mini-PC gebaut, nicht die KI.
struct VorschlagKarte: View {
    let vorschlag: Vorschlag
    @EnvironmentObject private var nova: Nova

    var body: some View {
        JaNeinKarte(symbol: "lightbulb", text: vorschlag.text, zusatz: nil, ja: "Ja, mach das", nein: "Nein", weglegen: { nova.vorschlagAusblenden(vorschlag) }) { wahl in
            await nova.vorschlagBeantworten(ja: wahl)
        }
    }
}

/// Karte zu einem Auftrag an Zero (042). Die Zusammenfassung ist nur ein Vorschlag; es gelten die eigenen Worte des Nutzers.
/// Die Übergabe bleibt gesperrt. Die Karte kann weiterhin abgelehnt werden.
struct AuftragKarteAnsicht: View {
    let karte: AuftragKarte
    @EnvironmentObject private var nova: Nova

    private var text: String {
        var teile = ["Was: " + karte.was]
        if !karte.warum.isEmpty { teile.append("Warum: " + karte.warum) }
        if !karte.fertig_wenn.isEmpty { teile.append("Fertig, wenn: " + karte.fertig_wenn) }
        return teile.joined(separator: "\n")
    }

    private var zusatz: String {
        var z = "Übergabe gesperrt. Der Nachweis für Face ID und einen getrennten lokalen Code fehlt.\nEin einzelner Entwicklungsauftrag an Zero mit folgendem Umfang\n" + karte.original
        z += "\nNach einer Übergabe könnte Zero den Auftrag lesen. Die Übergabe lässt sich nicht zurückholen. Keine System- oder Veröffentlichungsrechte."
        if let bis = karte.bis {
            z += "\nGültig bis " + Date(timeIntervalSince1970:Double(bis)).formatted(date:.abbreviated,time:.standard)
        } else { z += "\nAltstand ohne gültige Freigabe." }
        if karte.eingefuegt { z += "\nEnthält eingefügten Text. Der gilt nur als Information." }
        return z
    }

    var body: some View {
        JaNeinKarte(symbol: "lock", text: text, zusatz: zusatz, ja: nil, nein: "Ablehnen", weglegen: { nova.auftragAusblenden(karte) }) { wahl in
            await nova.auftragBeantworten(karte, ja: wahl)
        }
    }
}

/// Der eine dauerhafte Hinweis nach einer Umstellung von Nova. Kein Ja, kein Nein, kein Auftrag: nur lesen und
/// einmal bestätigen. Bis dahin bleibt er stehen, auch ohne Verbindung und nach einem Neustart der App.
struct UmstellungsKarte: View {
    let hinweis: Umstellungshinweis
    @EnvironmentObject private var nova: Nova
    @Environment(\.colorScheme) private var schema

    private var farbe: Tiefblau { .fuer(schema) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(farbe.tinte2)
                    .frame(width: 22)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: hinweis.titel)
                        .font(KP.dm(17,fett: true))
                        .foregroundStyle(farbe.tinte)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: hinweis.text)
                        .font(KP.dm(17))
                        .foregroundStyle(farbe.tinte)
                    if !hinweis.fuss.isEmpty {
                        Text(verbatim: hinweis.fuss)
                            .font(.footnote.monospaced())
                            .foregroundStyle(farbe.tinte2)
                            .textSelection(.enabled)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if case .verfallen(let kennung, _) = hinweis.anzeige {
                Button("Verstanden") { nova.umstellungVerstanden(kennung) }
                    .buttonStyle(Nebenknopf())
                    .accessibilityIdentifier("umstellung-verstanden")
                    .accessibilityHint("Blendet den Hinweis dauerhaft aus. Es wird nichts gesendet.")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glas()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("umstellungshinweis")
    }
}

/// Der leise Knopf neben dem Hauptknopf: nur ein Rand, gleiche Höhe.
struct Nebenknopf: ButtonStyle {
    @Environment(\.colorScheme) private var schema

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(KP.dm(15,fett: true))
            .foregroundStyle(Tiefblau.fuer(schema).tinte)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: Mass.fingerziel)
            .background(Capsule().stroke(Tiefblau.fuer(schema).tinte3, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Wohin die App springen kann, außer zu den vier Bereichen.
enum Ziel: Hashable {
    case verbindung
}

/// Der Satz mit Knopf, der überall steht, wo die Verbindung nach Hause fehlt.
struct VerbindenHinweis: View {
    let satz: String
    @Environment(\.colorScheme) private var schema

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(satz)
                .font(KP.dm(17))
                .foregroundStyle(Tiefblau.fuer(schema).tinte)
            NavigationLink(value: Ziel.verbindung) {
                Text("Mit Nova verbinden")
                    .font(KP.dm(15,fett: true))
                    .foregroundStyle(Tiefblau.fuer(schema).aufAktion)
                    .padding(.horizontal, 18)
                    .frame(minHeight: Mass.fingerziel)
                    .background(Capsule().fill(Tiefblau.fuer(schema).aktion))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glas()
    }
}
